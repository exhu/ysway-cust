package main

// The keyboard tab: available layouts and the chosen ones at the top, XKB
// options (layout switching, Compose key and others) at the bottom.

import tui "../../ovisiotui"
import sa "core:container/small_array"
import "core:fmt"
import "core:slice"
import "core:strings"

@(private = "file")
CMD_UP :: 110
@(private = "file")
CMD_DOWN :: 111
@(private = "file")
CMD_REMOVE :: 112
@(private = "file")
LIST_AVAILABLE :: 200
@(private = "file")
LIST_GROUPS :: 201
@(private = "file")
LIST_OPTIONS :: 202

KEYBOARD_STATUS_ITEMS := []tui.Status_Item {
	{"~F3~ Up", .F3, CMD_UP},
	{"~F4~ Down", .F4, CMD_DOWN},
	{"~F8~ Remove", .F8, CMD_REMOVE},
}

Keyboard_Screen :: struct {
	app:     ^tui.App,
	catalog: ^Xkb_Catalog,

	using settings: Settings(Keyboard_Settings),

	filter:         tui.Text_Model,
	filter_seen:    tui.Watch,
	available:      tui.List_Model,
	available_rows: [dynamic]int, // indices into catalog.layouts
	chosen:         tui.List_Model,
	groups:         tui.List_Model, // catalog.groups, then `unknown`
	group_shown:    int, // the group in `option_rows`
	options:        tui.List_Model,
	option_rows:    [dynamic]Xkb_Option, // of the selected group
	unknown:        [dynamic]string, // from the file, not in the catalog
	detail:         tui.Text_Model, // the selected option in full

	// Owned by the desktop.
	filter_input:  ^tui.Text_Input,
	available_box: ^tui.List_Box,
	chosen_box:    ^tui.List_Box,
	options_box:   ^tui.List_Box,
}

// `s` must not move afterwards: the widgets point to its models. Returns the
// page.
keyboard_screen_init :: proc(
	s: ^Keyboard_Screen,
	app: ^tui.App,
	catalog: ^Xkb_Catalog,
	settings: Settings(Keyboard_Settings),
) -> ^tui.Widget {
	s.app, s.catalog, s.settings = app, catalog, settings
	tui.text_model_init(&s.filter)
	s.filter_seen = tui.watch(&s.filter)
	tui.list_model_init(&s.available)
	tui.list_model_init(&s.chosen)
	tui.list_model_init(&s.groups)
	tui.list_model_init(&s.options)
	tui.text_model_init(&s.detail)

	for option in sa.slice(&s.current.options) {
		if !xkb_option_known(catalog, option) {
			append(&s.unknown, option)
		}
	}
	s.group_shown = -1

	page := build_widgets(s)
	keyboard_screen_refresh(s)
	return page
}

// Destroy after the App, whose widgets use the models.
keyboard_screen_destroy :: proc(s: ^Keyboard_Screen) {
	tui.text_model_destroy(&s.filter)
	tui.list_model_destroy(&s.available)
	tui.list_model_destroy(&s.chosen)
	tui.list_model_destroy(&s.groups)
	tui.list_model_destroy(&s.options)
	tui.text_model_destroy(&s.detail)
	delete(s.available_rows)
	delete(s.option_rows)
	delete(s.unknown)
}

@(private = "file")
build_widgets :: proc(s: ^Keyboard_Screen) -> ^tui.Widget {
	s.filter_input = tui.new_text_input(&s.filter)
	filter_row := tui.hbox(1)
	tui.add(filter_row, tui.new_label("~F~ilter:", s.filter_input))
	tui.add(filter_row, s.filter_input, 1)
	s.available_box = tui.new_list_box(&s.available)
	s.available_box.id = LIST_AVAILABLE
	left := tui.vbox(0)
	tui.add(left, filter_row)
	tui.add(left, s.available_box, 1)

	s.chosen_box = tui.new_list_box(&s.chosen)
	s.chosen_box.no_typeahead = true
	s.chosen_box.pref_height = MAX_LAYOUTS
	chosen := tui.vbox(0)
	tui.add(chosen, s.chosen_box, 1)
	hint := tui.new_label(
		"The first is used at login, and Sway shortcuts follow its keys.",
	)
	tui.label_set_wrap(hint, 2)
	tui.add(chosen, hint)

	groups := tui.new_list_box(&s.groups)
	groups.id = LIST_GROUPS
	groups.no_typeahead = true

	s.options_box = tui.new_list_box(&s.options)
	s.options_box.id = LIST_OPTIONS
	s.options_box.no_typeahead = true
	detail := tui.new_label(&s.detail)
	tui.label_set_wrap(detail, 3)
	options := tui.vbox(0)
	tui.add(options, s.options_box, 1)
	tui.add(options, detail)

	layouts_row := tui.new_split(
		true,
		tui.new_pane("Available layouts (Enter adds)", left),
		tui.new_pane("Your layouts (up to 4)", chosen),
		0.5,
	)
	options_row := tui.new_split(
		true,
		tui.new_pane("Options (* in use)", groups),
		tui.new_pane("Enter turns on or off", options),
		0.4,
	)
	return tui.new_split(false, layouts_row, options_row, 0.5)
}

// ----------------------------------------------------------- display --

// Bring the lists up to date with `s.current`.
keyboard_screen_refresh :: proc(s: ^Keyboard_Screen) {
	if tui.changed(&s.filter_seen) {
		refresh_available(s)
	}

	items := make([dynamic]string, context.temp_allocator)
	for l, i in sa.slice(&s.current.layouts) {
		text := layout_label(xkb_layout_name(s.catalog, l), l)
		append(&items, fmt.tprintf("%d %s", i + 1, text))
	}
	tui.list_model_set_items(&s.chosen, items[:], true)

	refresh_options(s)
}

@(private = "file")
option_on :: proc(s: ^Keyboard_Screen, code: string) -> bool {
	return slice.contains(sa.slice(&s.current.options), code)
}

@(private = "file")
refresh_options :: proc(s: ^Keyboard_Screen) {
	items := make([dynamic]string, context.temp_allocator)
	for group in s.catalog.groups {
		used := false
		for o in s.catalog.options {
			used |= o.group == group.code && option_on(s, o.code)
		}
		append(&items, fmt.tprintf("%s %s", used ? "*" : " ", group.name))
	}
	if len(s.unknown) > 0 {
		used := false
		for code in s.unknown {
			used |= option_on(s, code)
		}
		append(&items, fmt.tprintf("%s Unknown options", used ? "*" : " "))
	}
	tui.list_model_set_items(&s.groups, items[:], true)

	new_group := s.groups.selected != s.group_shown
	if new_group {
		load_group(s)
	}
	clear(&items)
	first_on := -1
	for o, i in s.option_rows {
		on := option_on(s, o.code)
		if on && first_on < 0 {
			first_on = i
		}
		append(&items, fmt.tprintf("[%s] %s", on ? "x" : " ", o.name))
	}
	tui.list_model_set_items(&s.options, items[:], !new_group)
	if new_group {
		// Start at the first option in use, which may be far down the list.
		tui.list_model_set_selected(&s.options, max(0, first_on))
	}
	refresh_detail(s)
}

@(private = "file")
load_group :: proc(s: ^Keyboard_Screen) {
	s.group_shown = s.groups.selected
	clear(&s.option_rows)
	if s.group_shown < len(s.catalog.groups) {
		group := s.catalog.groups[s.group_shown].code
		for o in s.catalog.options {
			if o.group == group {
				append(&s.option_rows, o)
			}
		}
		return
	}
	for code in s.unknown {
		append(&s.option_rows, Xkb_Option{"", code, code})
	}
}

// Long names do not fit in the list, so show the selected one below it.
@(private = "file")
refresh_detail :: proc(s: ^Keyboard_Screen) {
	text: string
	if len(s.option_rows) > 0 {
		o := s.option_rows[s.options.selected]
		text = o.code
		if o.name != o.code {
			text = fmt.tprintf("%s [%s]", o.name, o.code)
		}
	}
	tui.text_model_set(&s.detail, text)
}

@(private = "file")
refresh_available :: proc(s: ^Keyboard_Screen) {
	filter := strings.to_lower(
		strings.trim_space(s.filter.text),
		context.temp_allocator,
	)
	clear(&s.available_rows)
	items := make([dynamic]string, context.temp_allocator)
	for l, i in s.catalog.layouts {
		text := layout_label(l.name, l.layout)
		lower := strings.to_lower(text, context.temp_allocator)
		if !strings.contains(lower, filter) {
			continue
		}
		indent := l.variant == "" ? "" : "  "
		append(&s.available_rows, i)
		append(&items, fmt.tprintf("%s%s", indent, text))
	}
	tui.list_model_set_selected(&s.available, 0)
	tui.list_model_set_items(&s.available, items[:])
}

// "Russian (Belarus) [by(ru)]"; temp allocated.
@(private = "file")
layout_label :: proc(name: string, l: Layout) -> string {
	shown := name == "" ? "Unknown layout" : name
	return fmt.tprintf("%s [%s]", shown, layout_text(l))
}

// ------------------------------------------------------------ events --

keyboard_screen_handle :: proc(s: ^Keyboard_Screen, ev: tui.Event) {
	#partial switch ev.kind {
	case .Activated:
		switch ev.id {
		case CMD_UP:
			move(s, -1)
		case CMD_DOWN:
			move(s, 1)
		case CMD_REMOVE:
			remove(s)
		case LIST_AVAILABLE:
			add(s)
		case LIST_GROUPS:
			tui.app_focus(s.app, s.options_box)
		case LIST_OPTIONS:
			toggle_option(s)
		}
	case .Key:
		if ev.handled {
			break
		}
		if ev.key.key == .Delete && tui.app_is_focused(s.app, s.chosen_box) {
			remove(s)
		} else if ev.key.key == .Enter &&
		   tui.app_is_focused(s.app, s.filter_input) {
			tui.app_focus(s.app, s.available_box)
		}
	}
}

@(private = "file")
add :: proc(s: ^Keyboard_Screen) {
	if len(s.available_rows) == 0 {
		return
	}
	row := s.available_rows[s.available.selected]
	layout := s.catalog.layouts[row].layout
	if i, found := slice.linear_search(sa.slice(&s.current.layouts), layout);
	   found {
		tui.list_model_set_selected(&s.chosen, i)
		message(s, "Already added", "This layout is already in your list.")
		return
	}
	if !sa.append(&s.current.layouts, layout) {
		message(
			s,
			"Too many layouts",
			"The keyboard system allows at most 4 layouts. " +
			"Remove one with F8 first.",
		)
		return
	}
	keyboard_screen_refresh(s)
	tui.list_model_set_selected(&s.chosen, sa.len(s.current.layouts) - 1)
}

@(private = "file")
remove :: proc(s: ^Keyboard_Screen) {
	if sa.len(s.current.layouts) == 1 {
		message(s, "Last layout", "At least one layout is needed.")
		return
	}
	sa.ordered_remove(&s.current.layouts, s.chosen.selected)
}

@(private = "file")
move :: proc(s: ^Keyboard_Screen, delta: int) {
	layouts := sa.slice(&s.current.layouts)
	from := s.chosen.selected
	to := from + delta
	if to < 0 || to >= len(layouts) {
		return
	}
	slice.swap(layouts, from, to)
	tui.list_model_set_selected(&s.chosen, to)
}

@(private = "file")
toggle_option :: proc(s: ^Keyboard_Screen) {
	if len(s.option_rows) == 0 {
		return
	}
	code := s.option_rows[s.options.selected].code
	if !keyboard_settings_toggle_option(&s.current, code) {
		message(s, "Too many options", "No more options can be added.")
	}
}

@(private = "file")
message :: proc(s: ^Keyboard_Screen, title, text: string) {
	tui.app_message_box(s.app, title, text)
}
