package main

// The keyboard screen: available layouts and the chosen ones at the top, XKB
// options (layout switching, Compose key and others) at the bottom.

import tui "../../ovisiotui"
import sa "core:container/small_array"
import "core:fmt"
import "core:slice"
import "core:strings"

@(private = "file")
CMD_SAVE :: 100
@(private = "file")
CMD_UP :: 101
@(private = "file")
CMD_DOWN :: 102
@(private = "file")
CMD_TRY :: 103
@(private = "file")
CMD_REMOVE :: 104
@(private = "file")
CMD_QUIT :: 105
@(private = "file")
LIST_AVAILABLE :: 200
@(private = "file")
LIST_GROUPS :: 201
@(private = "file")
LIST_OPTIONS :: 202

@(private = "file")
ID_DISCARD :: 300

@(private = "file")
MESSAGE_WIDTH :: 60
@(private = "file")
DETAIL_LINES :: 3
@(private = "file")
DETAIL_WIDTH :: 40 // until the real width is known

Keyboard_Screen :: struct {
	app:     ^tui.App,
	catalog: ^Xkb_Catalog,
	path:    string,
	sway:    Sway_Runner,

	// What the file has, what the screen shows and what Sway uses.
	saved:   Keyboard_Settings,
	current: Keyboard_Settings,
	live:    Keyboard_Settings,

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
	info:           tui.Text_Model,

	// Owned by the desktop.
	filter_input:  ^tui.Text_Input,
	available_box: ^tui.List_Box,
	chosen_box:    ^tui.List_Box,
	options_box:   ^tui.List_Box,
}

// Load everything and run the screen until the user quits. Returns an error
// message (temp allocated), "" on success.
keyboard_run :: proc(path_arg: string) -> string {
	// The event loop frees the temp allocator, where the path may be.
	path := strings.clone(path_arg)
	defer delete(path)

	catalog: Xkb_Catalog
	defer xkb_catalog_destroy(&catalog)
	if error := xkb_catalog_load(&catalog); error != "" {
		return error
	}
	text, read_error := keyboard_conf_read(path)
	defer delete(text)
	if read_error != "" {
		return read_error
	}
	settings, parse_error := keyboard_conf_parse(text)
	if parse_error != "" {
		return fmt.tprintf("%s: %s", path, parse_error)
	}

	s: Keyboard_Screen
	defer keyboard_screen_destroy(&s) // after the App: it owns the models
	app: tui.App
	tui.app_init(&app)
	defer tui.app_destroy(&app)
	keyboard_screen_init(&s, &app, &catalog, path, settings, sway_runner())
	for keyboard_screen_step(&s) {}
	return ""
}

// `s` must not move afterwards: the widgets point to its models.
keyboard_screen_init :: proc(
	s: ^Keyboard_Screen,
	app: ^tui.App,
	catalog: ^Xkb_Catalog,
	path: string,
	settings: Keyboard_Settings,
	sway: Sway_Runner,
) {
	s.app, s.catalog, s.path, s.sway = app, catalog, path, sway
	s.saved, s.current, s.live = settings, settings, settings
	tui.text_model_init(&s.filter)
	s.filter_seen = tui.watch(&s.filter)
	tui.list_model_init(&s.available)
	tui.list_model_init(&s.chosen)
	tui.list_model_init(&s.groups)
	tui.list_model_init(&s.options)
	tui.text_model_init(&s.detail)
	tui.text_model_init(&s.info)

	for option in sa.slice(&s.current.options) {
		if !xkb_option_known(catalog, option) {
			append(&s.unknown, option)
		}
	}
	s.group_shown = -1

	build_widgets(s)
	refresh(s)
}

// Destroy after the App, whose widgets use the models.
keyboard_screen_destroy :: proc(s: ^Keyboard_Screen) {
	tui.text_model_destroy(&s.filter)
	tui.list_model_destroy(&s.available)
	tui.list_model_destroy(&s.chosen)
	tui.list_model_destroy(&s.groups)
	tui.list_model_destroy(&s.options)
	tui.text_model_destroy(&s.detail)
	tui.text_model_destroy(&s.info)
	delete(s.available_rows)
	delete(s.option_rows)
	delete(s.unknown)
}

@(private = "file")
build_widgets :: proc(s: ^Keyboard_Screen) {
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
	tui.add(
		chosen,
		tui.new_label(
			"The first is used at login, and Sway\nshortcuts follow its keys.",
		),
	)

	groups := tui.new_list_box(&s.groups)
	groups.id = LIST_GROUPS
	groups.no_typeahead = true

	s.options_box = tui.new_list_box(&s.options)
	s.options_box.id = LIST_OPTIONS
	s.options_box.no_typeahead = true
	detail := tui.new_label(&s.detail)
	detail.plain = true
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
	root := tui.new_split(false, layouts_row, options_row, 0.5)
	tui.desktop_set_root(s.app.desktop, root)
	status := tui.new_status_bar(
		{
			{"~F2~ Save", .F2, CMD_SAVE},
			{"~F3~ Up", .F3, CMD_UP},
			{"~F4~ Down", .F4, CMD_DOWN},
			{"~F5~ Try", .F5, CMD_TRY},
			{"~F8~ Remove", .F8, CMD_REMOVE},
			{"~F10~ Quit", .F10, CMD_QUIT},
		},
	)
	status.info = &s.info
	tui.desktop_set_status(s.app.desktop, status)
}

// ----------------------------------------------------------- display --

// Bring the lists and the status text up to date with `s.current`.
@(private = "file")
refresh :: proc(s: ^Keyboard_Screen) {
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

	info: string
	if !keyboard_settings_equal(&s.current, &s.saved) {
		trying := keyboard_settings_equal(&s.current, &s.live)
		info = trying ? "Trying, not saved" : "Not saved"
	}
	tui.text_model_set(&s.info, info)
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

// Long names do not fit in the list, so show the selected one below it. The
// height stays the same for all but the longest names.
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
	width := s.options_box.rect.w
	text = wrap(text, width > 0 ? width : DETAIL_WIDTH)
	for _ in strings.count(text, "\n") + 1 ..< DETAIL_LINES {
		text = fmt.tprintf("%s\n", text)
	}
	// The label does not count a last empty line, hence the space.
	tui.text_model_set(&s.detail, fmt.tprintf("%s ", text))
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

// Handle one event; false when the program should end.
keyboard_screen_step :: proc(s: ^Keyboard_Screen, timeout_ms := -1) -> bool {
	free_all(context.temp_allocator)
	ev, ok := tui.app_poll(s.app, timeout_ms)
	if !ok {
		return !confirm_quit(s)
	}
	#partial switch ev.kind {
	case .Activated:
		switch ev.id {
		case CMD_SAVE:
			save(s)
		case CMD_TRY:
			try(s)
		case CMD_UP:
			move(s, -1)
		case CMD_DOWN:
			move(s, 1)
		case CMD_REMOVE:
			remove(s)
		case CMD_QUIT:
			return !confirm_quit(s)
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
		focused := s.app.ctx.focused
		if ev.key.key == .Delete && focused == s.chosen_box {
			remove(s)
		} else if ev.key.key == .Enter && focused == s.filter_input {
			tui.app_focus(s.app, s.available_box)
		}
	}
	refresh(s)
	return true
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
			"The keyboard system allows at most 4 layouts.\n" +
			"Remove one with F8 first.",
		)
		return
	}
	refresh(s)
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

// Make Sway use `settings`. If it refuses, go back to what it used before.
@(private = "file")
apply :: proc(s: ^Keyboard_Screen, settings: ^Keyboard_Settings) -> bool {
	error := sway_apply_keyboard(s.sway, settings)
	if error == "" {
		s.live = settings^
		return true
	}
	if again := sway_apply_keyboard(s.sway, &s.live); again != "" {
		error = fmt.tprintf(
			"%s\n\nThe previous settings could not be restored either.\n" +
			"Reload Sway to get the saved ones.",
			error,
		)
	}
	message(s, "Sway refused the settings", error)
	return false
}

@(private = "file")
try :: proc(s: ^Keyboard_Screen) {
	if s.sway.run == nil {
		message(s, "Try", "Sway is not running, so there is nothing to try.")
		return
	}
	apply(s, &s.current)
}

// Apply, then write the file, so that settings Sway refuses are never saved.
@(private = "file")
save :: proc(s: ^Keyboard_Screen) -> bool {
	if s.sway.run != nil && !apply(s, &s.current) {
		return false
	}
	if error := keyboard_conf_save(s.path, &s.current); error != "" {
		message(s, "Not saved", error)
		return false
	}
	s.saved = s.current
	if !keyboard_conf_is_included(s.path) {
		name := s.path[strings.last_index(s.path, "/") + 1:]
		message(
			s,
			"One more step",
			fmt.tprintf(
				"Saved, but Sway's config does not include this file.\n" +
				"Replace its xkb_ lines with:\n\ninclude %s",
				name,
			),
		)
	}
	return true
}

// True if the program may end. Settings that were tried but not saved are
// undone in Sway.
@(private = "file")
confirm_quit :: proc(s: ^Keyboard_Screen) -> bool {
	s.app.quitting = false // Ctrl+C sets it, and a dialog could not run
	backend := s.app.backend
	// When the terminal is closed or the program is being ended, do not ask.
	if !tui.backend_quit_requested(backend) &&
	   !keyboard_settings_equal(&s.current, &s.saved) {
		choice := tui.app_message_box(
			s.app,
			"Quit",
			"The keyboard settings are not saved.",
			{"~S~ave", "~D~iscard", "~C~ancel"},
			{tui.ID_OK, ID_DISCARD, tui.ID_CANCEL},
		)
		if choice == tui.ID_OK {
			return save(s)
		}
		if choice != ID_DISCARD && !tui.backend_quit_requested(backend) {
			return false
		}
	}
	if !keyboard_settings_equal(&s.live, &s.saved) {
		// If this fails the user is told, but can still leave.
		apply(s, &s.saved)
	}
	return true
}

@(private = "file")
message :: proc(s: ^Keyboard_Screen, title, text: string) {
	tui.app_message_box(s.app, title, wrap(text, MESSAGE_WIDTH))
}

// Break lines at spaces so that they fit in `width` columns; longer words
// are left whole. Temp allocated.
wrap :: proc(text: string, width: int) -> string {
	b := strings.builder_make(context.temp_allocator)
	column := 0
	rest := text
	for line in strings.split_lines_iterator(&rest) {
		if strings.builder_len(b) > 0 {
			strings.write_byte(&b, '\n')
		}
		column = 0
		words := line
		for word in strings.split_iterator(&words, " ") {
			n := strings.rune_count(word)
			if column > 0 && column + 1 + n > width {
				strings.write_byte(&b, '\n')
				column = 0
			} else if column > 0 {
				strings.write_byte(&b, ' ')
				column += 1
			}
			strings.write_string(&b, word)
			column += n
		}
	}
	return strings.to_string(b)
}
