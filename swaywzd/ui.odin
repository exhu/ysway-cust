package main

// The program's window: a tab for each group of settings, and what they
// share: the event loop, trying, saving and quitting. The appearance tab is
// about swaywzd itself: it is tried and saved too, but not through Sway.

import tui "../../ovisiotui"

CMD_SAVE :: 100
CMD_TRY :: 101
CMD_QUIT :: 102

@(private = "file")
ID_DISCARD :: 300

@(private = "file")
Page :: enum {
	Keyboard,
	Cursor,
	Power,
	Appearance,
}

Shell :: struct {
	app:       ^tui.App,
	sway:      Sway_Runner,
	keyboard:  Keyboard_Screen,
	cursor:    Cursor_Screen,
	power:     Idle_Screen,
	theme:     Theme_Screen,
	page:      tui.Choice_Model, // a Page
	page_seen: tui.Watch,
	info:      tui.Text_Model,
	// Shown instead of the usual info until the next key or click. A literal.
	notice:    string,
}

// Load everything and run until the user quits. The other settings are in
// files next to `keyboard_path`; the colour theme is in `theme_path`, or not
// saved if that is "". Returns an error message (temp allocated), "" on
// success.
shell_run :: proc(keyboard_path, theme_path: string) -> string {
	xkb: Xkb_Catalog
	defer xkb_catalog_destroy(&xkb)
	if error := xkb_catalog_load(&xkb); error != "" {
		return error
	}
	themes: Cursor_Catalog
	defer cursor_catalog_destroy(&themes)
	cursor_catalog_load(&themes, cursor_theme_dirs())

	keyboard: Settings(Keyboard_Settings)
	defer settings_destroy(&keyboard)
	error := settings_load(&keyboard, KEYBOARD_KIND, keyboard_path)
	if error != "" {
		return error
	}
	cursor: Settings(Cursor_Settings)
	defer settings_destroy(&cursor)
	cursor_path := conf_sibling_path(keyboard_path, "cursor.conf")
	error = settings_load(&cursor, CURSOR_KIND, cursor_path)
	if error != "" {
		return error
	}

	idle: Settings(Idle_Settings)
	defer settings_destroy(&idle)
	idle_path := conf_sibling_path(keyboard_path, "scripts/idle.conf")
	error = settings_load(&idle, IDLE_KIND, idle_path)
	if error != "" {
		return error
	}

	sh: Shell
	defer shell_destroy(&sh) // after the App: it owns the models
	app: tui.App
	tui.app_init(&app)
	defer tui.app_destroy(&app)
	shell_init(
		&sh,
		&app,
		&xkb,
		&themes,
		keyboard,
		cursor,
		idle,
		sway_runner(),
		theme_path,
	)
	for shell_step(&sh) {}
	return ""
}

// `sh` must not move afterwards: the widgets point to its models. The
// catalogs and the settings' texts must outlive it.
shell_init :: proc(
	sh: ^Shell,
	app: ^tui.App,
	xkb: ^Xkb_Catalog,
	themes: ^Cursor_Catalog,
	keyboard: Settings(Keyboard_Settings),
	cursor: Settings(Cursor_Settings),
	idle: Settings(Idle_Settings),
	sway: Sway_Runner,
	theme_path: string,
) {
	sh.app, sh.sway = app, sway
	tui.choice_model_init(&sh.page)
	sh.page_seen = tui.watch(&sh.page)
	tui.text_model_init(&sh.info)

	tabs := tui.new_tabs(&sh.page)
	page := keyboard_screen_init(&sh.keyboard, app, xkb, keyboard)
	tui.tabs_add(tabs, "~K~eyboard", page)
	page = cursor_screen_init(&sh.cursor, themes, cursor)
	tui.tabs_add(tabs, "~M~ouse cursor", page)
	page = idle_screen_init(&sh.power, idle)
	tui.tabs_add(tabs, "~P~ower", page)
	page = theme_screen_init(&sh.theme, app, theme_path)
	tui.tabs_add(tabs, "~A~ppearance", page)
	tui.desktop_set_root(app.desktop, tabs)
	refresh(sh)
}

// Destroy after the App, whose widgets use the models.
shell_destroy :: proc(sh: ^Shell) {
	keyboard_screen_destroy(&sh.keyboard)
	cursor_screen_destroy(&sh.cursor)
	idle_screen_destroy(&sh.power)
	theme_screen_destroy(&sh.theme)
	tui.text_model_destroy(&sh.info)
}

// Handle one event; false when the program should end.
shell_step :: proc(sh: ^Shell, timeout_ms := -1) -> bool {
	free_all(context.temp_allocator)
	ev, ok := tui.app_poll(sh.app, timeout_ms)
	if !ok {
		return !confirm_quit(sh)
	}
	// A command comes after its key or click, so its notice stays.
	if ev.kind == .Key || (ev.kind == .Mouse && ev.mouse.kind == .Press) {
		sh.notice = ""
	}
	cursor_screen_handle(&sh.cursor)
	keyboard_screen_handle(&sh.keyboard, ev)
	idle_screen_handle(&sh.power)
	if ev.kind == .Activated {
		switch ev.id {
		case CMD_SAVE:
			changes := unsaved(sh) || untried(sh)
			if save(sh) {
				sh.notice = changes ? "Saved" : "Nothing to save"
			}
		case CMD_TRY:
			try(sh)
		case CMD_QUIT:
			return !confirm_quit(sh)
		}
	}
	refresh(sh)
	return true
}

@(private = "file")
refresh :: proc(sh: ^Shell) {
	keyboard_screen_refresh(&sh.keyboard)
	cursor_screen_refresh(&sh.cursor)
	if tui.changed(&sh.page_seen) {
		items := make([dynamic]tui.Status_Item, context.temp_allocator)
		append(&items, tui.Status_Item{"~F2~ Save", .F2, CMD_SAVE})
		append(&items, tui.Status_Item{"~F5~ Try", .F5, CMD_TRY})
		if Page(sh.page.selected) == .Keyboard {
			append(&items, ..KEYBOARD_STATUS_ITEMS)
		}
		append(&items, tui.Status_Item{"~F10~ Quit", .F10, CMD_QUIT})
		status := tui.new_status_bar(items[:])
		status.info = &sh.info
		tui.desktop_set_status(sh.app.desktop, status)
	}

	info := sh.notice
	if info == "" && unsaved(sh) {
		info = untried(sh) ? "Not saved" : "Trying, not saved"
	}
	tui.text_model_set(&sh.info, info)
}

@(private = "file")
unsaved :: proc(sh: ^Shell) -> bool {
	return sway_unsaved(sh) || theme_screen_unsaved(&sh.theme)
}

@(private = "file")
untried :: proc(sh: ^Shell) -> bool {
	return sway_untried(sh) || theme_screen_untried(&sh.theme)
}

// The same, for the settings that Sway uses.
@(private = "file")
sway_unsaved :: proc(sh: ^Shell) -> bool {
	return(
		settings_unsaved(&sh.keyboard.settings) ||
		settings_unsaved(&sh.cursor.settings) ||
		settings_unsaved(&sh.power.settings) \
	)
}

@(private = "file")
sway_untried :: proc(sh: ^Shell) -> bool {
	return(
		settings_untried(&sh.keyboard.settings) ||
		settings_untried(&sh.cursor.settings) ||
		settings_untried(&sh.power.settings) \
	)
}

@(private = "file")
try :: proc(sh: ^Shell) {
	theme := theme_screen_unsaved(&sh.theme) || theme_screen_untried(&sh.theme)
	theme_screen_try(&sh.theme)
	sway := sway_unsaved(sh) || sway_untried(sh)
	if sh.sway.run == nil {
		if sway || !theme {
			text := "Sway is not running, so there is nothing to try."
			tui.app_message_box(sh.app, "Try", text)
		}
		return
	}
	if !sway && !theme {
		sh.notice = "Nothing to try"
		return
	}
	accepted(sh, settings_try(&sh.keyboard.settings, sh.sway))
	accepted(sh, settings_try(&sh.cursor.settings, sh.sway))
	accepted(sh, settings_try(&sh.power.settings, sh.sway))
}

// Tell the user about an error from Sway; true if there is none.
@(private = "file")
accepted :: proc(sh: ^Shell, error: string) -> bool {
	if error != "" {
		tui.app_message_box(sh.app, "Sway refused the settings", error)
	}
	return error == ""
}

// Save all tabs; false if something could not be saved.
@(private = "file")
save :: proc(sh: ^Shell) -> bool {
	keyboard := save_settings(sh, &sh.keyboard.settings)
	cursor := save_settings(sh, &sh.cursor.settings)
	power := save_settings(sh, &sh.power.settings)
	error := theme_screen_save(&sh.theme)
	if error != "" {
		tui.app_message_box(sh.app, "Not saved", error)
	}
	return keyboard && cursor && power && error == ""
}

// Apply, then write the file, so that settings Sway refuses are never saved.
@(private = "file")
save_settings :: proc(sh: ^Shell, s: ^Settings($T)) -> bool {
	if !accepted(sh, settings_try(s, sh.sway)) {
		return false
	}
	if !settings_unsaved(s) {
		return true
	}
	if error := settings_write(s); error != "" {
		tui.app_message_box(sh.app, "Not saved", error)
		return false
	}
	if text := s.kind.hint(s.path); text != "" {
		tui.app_message_box(sh.app, "One more step", text)
	}
	return true
}

// True if the program may end. Settings that were tried but not saved are
// undone in Sway.
@(private = "file")
confirm_quit :: proc(sh: ^Shell) -> bool {
	tui.app_cancel_quit(sh.app) // a dialog could not run otherwise
	// When the terminal is closed or the program is being ended, do not ask.
	if !tui.app_quit_requested(sh.app) && unsaved(sh) {
		choice := tui.app_message_box(
			sh.app,
			"Quit",
			"The settings are not saved.",
			{"~S~ave", "~D~iscard", "~C~ancel"},
			{tui.ID_OK, ID_DISCARD, tui.ID_CANCEL},
		)
		if choice == tui.ID_OK {
			return save(sh)
		}
		if choice != ID_DISCARD && !tui.app_quit_requested(sh.app) {
			return false
		}
	}
	// If this fails the user is told, but can still leave.
	accepted(sh, settings_undo(&sh.keyboard.settings, sh.sway))
	accepted(sh, settings_undo(&sh.cursor.settings, sh.sway))
	accepted(sh, settings_undo(&sh.power.settings, sh.sway))
	return true
}
