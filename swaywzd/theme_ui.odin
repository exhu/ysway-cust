package main

// The appearance tab: swaywzd's own colour theme. It is tried and saved like
// the other settings, but it is not a Sway setting, so Sway has no part in it.

import tui "../../ovisiotui"
import "core:fmt"
import "core:os"
import "core:strings"

// The file the theme is saved in; "" if there is no config directory.
theme_conf_path :: proc(allocator := context.allocator) -> string {
	base, err := os.user_config_dir(context.temp_allocator)
	if err != nil {
		return ""
	}
	return strings.concatenate({base, "/swaywzd/theme.conf"}, allocator)
}

// The index in `tui.BUILTIN_THEMES` of the theme the file at `path` names; 0,
// the default, if it names none or cannot be read.
theme_load :: proc(path: string) -> int {
	if path == "" {
		return 0
	}
	text, error := conf_read(path, context.temp_allocator)
	if error != "" {
		return 0
	}
	for line in strings.split_lines_iterator(&text) {
		command, name := conf_next_word(line)
		if command != "theme" {
			continue
		}
		theme, ok := tui.theme_by_name(strings.trim_space(name))
		if !ok {
			continue
		}
		for make_theme, i in tui.BUILTIN_THEMES {
			if make_theme().name == theme.name {
				return i
			}
		}
	}
	return 0
}

// Returns an error message (temp allocated), "" on success.
theme_save :: proc(path, name: string) -> string {
	return conf_write(path, fmt.tprintf("theme %s\n", name))
}

Theme_Screen :: struct {
	app:     ^tui.App,
	path:    string, // "" if the theme cannot be saved
	themes:  tui.List_Model,
	// In tui.BUILTIN_THEMES, as is the chosen one, `themes.selected`.
	applied: int,
	saved:   int,
}

// `s` must not move afterwards: the widgets point to its models. Applies the saved theme and returns the page.
theme_screen_init :: proc(
	s: ^Theme_Screen,
	app: ^tui.App,
	path: string,
) -> ^tui.Widget {
	s.app, s.path = app, strings.clone(path)
	s.saved = theme_load(path)
	s.applied = s.saved
	tui.list_model_init(&s.themes)
	themes := tui.BUILTIN_THEMES
	names: [len(tui.BUILTIN_THEMES)]string
	for make_theme, i in themes {
		names[i] = make_theme().name
	}
	tui.list_model_set_items(&s.themes, names[:])
	tui.list_model_set_selected(&s.themes, s.applied)
	tui.app_set_theme(app, themes[s.applied]())
	list := tui.new_list_box(&s.themes)
	list.id = CMD_TRY
	return tui.new_pane("Colour theme (Enter tries)", list)
}

// Destroy after the App, whose widgets use the model.
theme_screen_destroy :: proc(s: ^Theme_Screen) {
	delete(s.path)
	tui.list_model_destroy(&s.themes)
}

theme_screen_unsaved :: proc(s: ^Theme_Screen) -> bool {
	return s.themes.selected != s.saved
}

// True if another theme is shown than the chosen one.
theme_screen_untried :: proc(s: ^Theme_Screen) -> bool {
	return s.themes.selected != s.applied
}

// Show the chosen theme.
theme_screen_try :: proc(s: ^Theme_Screen) {
	if !theme_screen_untried(s) {
		return
	}
	s.applied = s.themes.selected
	themes := tui.BUILTIN_THEMES
	tui.app_set_theme(s.app, themes[s.applied]())
}

// Show the chosen theme and write it to the file. Returns an error message
// (temp allocated), "" on success.
theme_screen_save :: proc(s: ^Theme_Screen) -> string {
	theme_screen_try(s)
	if !theme_screen_unsaved(s) {
		return ""
	}
	if s.path != "" {
		themes := tui.BUILTIN_THEMES
		if error := theme_save(s.path, themes[s.applied]().name); error != "" {
			return error
		}
	}
	s.saved = s.applied
	return ""
}
