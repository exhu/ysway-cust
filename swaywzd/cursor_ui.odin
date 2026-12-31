package main

// The mouse cursor tab: themes on the left, sizes on the right. The selected
// rows are the settings.

import tui "../../ovisiotui"
import "core:fmt"
import "core:slice"

Cursor_Screen :: struct {
	using settings: Settings(Cursor_Settings),
	theme_rows:     [dynamic]Cursor_Theme,
	themes:         tui.List_Model,
	size_rows:      [dynamic]int,
	sizes:          tui.List_Model,
	note:           tui.Text_Model,
}

// `s` must not move afterwards: the widgets point to its models. Returns the
// page.
cursor_screen_init :: proc(
	s: ^Cursor_Screen,
	catalog: ^Cursor_Catalog,
	settings: Settings(Cursor_Settings),
) -> ^tui.Widget {
	s.settings = settings
	tui.list_model_init(&s.themes)
	tui.list_model_init(&s.sizes)
	tui.text_model_init(&s.note)

	append(&s.theme_rows, ..catalog.themes)
	if find_theme(catalog.themes, s.current.theme) == nil {
		append(&s.theme_rows, Cursor_Theme{code = s.current.theme})
	}
	items := make([dynamic]string, context.temp_allocator)
	selected := 0
	for theme, i in s.theme_rows {
		name := theme.name == "" ? "Not installed" : theme.name
		append(&items, fmt.tprintf("%s [%s]", name, theme.code))
		if theme.code == s.current.theme {
			selected = i
		}
	}
	tui.list_model_set_items(&s.themes, items[:])
	tui.list_model_set_selected(&s.themes, selected)
	cursor_screen_refresh(s)

	themes := tui.new_list_box(&s.themes)
	themes.id = CMD_TRY
	sizes := tui.new_list_box(&s.sizes)
	sizes.id = CMD_TRY
	note := tui.new_label(&s.note)
	tui.label_set_wrap(note, 5)
	right := tui.vbox(0)
	tui.add(right, sizes, 1)
	tui.add(right, note)
	return tui.new_split(
		true,
		tui.new_pane("Themes (Enter tries)", themes),
		tui.new_pane("Sizes (Enter tries)", right),
		0.5,
	)
}

// Destroy after the App, whose widgets use the models.
cursor_screen_destroy :: proc(s: ^Cursor_Screen) {
	tui.list_model_destroy(&s.themes)
	tui.list_model_destroy(&s.sizes)
	tui.text_model_destroy(&s.note)
	delete(s.theme_rows)
	delete(s.size_rows)
}

// Take the settings from the lists. Call after every event.
cursor_screen_handle :: proc(s: ^Cursor_Screen) {
	s.current.theme = s.theme_rows[s.themes.selected].code
	s.current.size = s.size_rows[s.sizes.selected]
}

// Bring the sizes and the note up to date with `s.current`.
cursor_screen_refresh :: proc(s: ^Cursor_Screen) {
	theme := s.theme_rows[s.themes.selected]
	clear(&s.size_rows)
	append(&s.size_rows, ..theme.sizes)
	// Changing the theme does not change the size, even if it lacks it.
	for size in ([]int{s.current.size, s.saved.size}) {
		if !slice.contains(s.size_rows[:], size) {
			append(&s.size_rows, size)
		}
	}
	slice.sort(s.size_rows[:])

	items := make([dynamic]string, context.temp_allocator)
	selected := 0
	for size, i in s.size_rows {
		known := slice.contains(theme.sizes, size)
		mark := known || theme.name == "" ? "" : "  not in this theme"
		append(&items, fmt.tprintf("%d%s", size, mark))
		if size == s.current.size {
			selected = i
		}
	}
	tui.list_model_set_items(&s.sizes, items[:], true)
	tui.list_model_set_selected(&s.sizes, selected)

	note :=
		"Open programs may keep the old cursor until they are restarted. " +
		"GTK programs have their own cursor setting, which swaywzd does " +
		"not change."
	if theme.name == "" {
		note = "This theme is not installed, so another one is shown."
	}
	tui.text_model_set(&s.note, note)
}
