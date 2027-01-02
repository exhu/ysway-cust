#+test
package main

import tui "../../ovisiotui"
import sa "core:container/small_array"
import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"
import "core:testing"

LST :: `! model
  pc105           Generic 105-key PC

! layout
  us              English (US)
  ru              Russian
  by              Belarusian
  de              German
  fr              French

! variant
  ru              by: Russian (Belarus)
  phonetic        ru: Russian (phonetic)

! option
  grp                  Switching to another layout
  grp:win_space_toggle Win+Space
  grp:alt_shift_toggle Alt+Shift
  grp:odd              The "&lt; &gt;" key
  currencysign         Currency signs
  eurosign:e           Euro on E
  Compose key          Position of Compose key
  compose:ralt         Right Alt
  compose:menu         Menu
  compose:menu         Menu
`

CONF :: `# my keyboard
input type:keyboard {
    xkb_layout us,by
    xkb_variant ,ru
    xkb_options compose:ralt,grp:win_space_toggle
    repeat_rate 40
}
`

// --------------------------------------------------------------- xkb --

@(test)
test_xkb_catalog :: proc(t: ^testing.T) {
	c: Xkb_Catalog
	xkb_catalog_parse(&c, strings.clone(LST))
	defer xkb_catalog_destroy(&c)
	names := make([dynamic]string, context.temp_allocator)
	for l in c.layouts {
		append(&names, l.name)
	}
	// Sorted by name, each followed by its variants.
	testing.expect_value(
		t,
		strings.join(names[:], "|", context.temp_allocator),
		"Belarusian|Russian (Belarus)|English (US)|French|German|" +
		"Russian|Russian (phonetic)",
	)
	testing.expect_value(
		t,
		xkb_layout_name(&c, {"by", "ru"}),
		"Russian (Belarus)",
	)
	testing.expect_value(t, c.options[2].name, `The "< >" key`)
	testing.expect_value(
		t,
		c.options[3],
		Xkb_Option{"currencysign", "eurosign:e", "Euro on E"},
	)
	testing.expect_value(t, len(c.options), 6) // without the repeated one
	testing.expect_value(t, len(c.groups), 3)
	testing.expect_value(
		t,
		c.groups[1],
		Xkb_Option_Group{"Compose key", "Position of Compose key"},
	)
	testing.expect_value(t, c.groups[2].code, "currencysign")
}

// ---------------------------------------------------- keyboard.conf --

@(private = "file")
parse :: proc(
	t: ^testing.T,
	text: string,
	loc := #caller_location,
) -> Keyboard_Settings {
	s, error := keyboard_conf_parse(text)
	testing.expect_value(t, error, "", loc)
	return s
}

@(test)
test_conf_round_trip :: proc(t: ^testing.T) {
	s := parse(t, CONF)
	layout, variant, options := keyboard_settings_values(&s)
	testing.expect_value(t, layout, "us,by")
	testing.expect_value(t, variant, ",ru")
	testing.expect_value(t, options, "compose:ralt,grp:win_space_toggle")
	testing.expect_value(t, keyboard_conf_render(CONF, &s), CONF)
}

@(test)
test_conf_change_keeps_the_rest :: proc(t: ^testing.T) {
	s := parse(t, CONF)
	sa.ordered_remove(&s.layouts, 1)
	keyboard_settings_toggle_option(&s, "grp:win_space_toggle")
	want := `# my keyboard
input type:keyboard {
    xkb_layout us
    xkb_variant ""
    xkb_options compose:ralt
    repeat_rate 40
}
`
	got := keyboard_conf_render(CONF, &s)
	testing.expect_value(t, got, want)
	again := parse(t, got)
	testing.expect(t, keyboard_settings_equal(&s, &again))
}

@(test)
test_conf_other_forms :: proc(t: ^testing.T) {
	// No file: Sway's default, and a complete new file.
	empty := parse(t, "")
	testing.expect_value(t, sa.get(empty.layouts, 0), Layout{"us", ""})
	testing.expect_value(
		t,
		keyboard_conf_render("", &empty),
		NEW_FILE_HEADER + "input type:keyboard {\n    xkb_layout us\n}\n",
	)

	// One line per setting, quotes, and the variant inside the layout.
	single := "input \"type:keyboard\" xkb_layout \"us,by(ru)\"\n"
	s := parse(t, single)
	testing.expect_value(t, sa.get(s.layouts, 1), Layout{"by", "ru"})
	testing.expect_value(
		t,
		keyboard_conf_render(single, &s),
		"input \"type:keyboard\" xkb_layout us,by\n" +
		"input type:keyboard {\n    xkb_variant ,ru\n}\n",
	)

	// Missing lines go into the block, also with `{` on its own line.
	// Another device's settings are left alone.
	text :=
		"input 1:2:x {\n xkb_layout fr\n}\n" +
		"input type:keyboard\n{\n    repeat_rate 40\n}\n"
	s = parse(t, text)
	testing.expect_value(t, sa.get(s.layouts, 0), Layout{"us", ""})
	testing.expect_value(
		t,
		keyboard_conf_render(text, &s),
		"input 1:2:x {\n xkb_layout fr\n}\n" +
		"input type:keyboard\n{\n    repeat_rate 40\n" +
		"    xkb_layout us\n}\n",
	)
}

@(test)
test_conf_errors :: proc(t: ^testing.T) {
	for value in ([]string{"$layouts", "us,de,fr,ru,by", `us"; exec x`}) {
		_, error := keyboard_conf_parse(
			fmt.tprintf("input type:keyboard xkb_layout %s\n", value),
		)
		testing.expectf(t, error != "", "%s was accepted", value)
	}
}

@(test)
test_commands :: proc(t: ^testing.T) {
	s := parse(t, CONF)
	testing.expect_value(
		t,
		strings.join(sway_keyboard_commands(&s), "\n", context.temp_allocator),
		`input type:keyboard xkb_variant ""` +
		"\n" +
		`input type:keyboard xkb_layout "us,by"` +
		"\n" +
		`input type:keyboard xkb_variant ",ru"` +
		"\n" +
		`input type:keyboard xkb_options "compose:ralt,grp:win_space_toggle"`,
	)
}

// ------------------------------------------------------------ screen --

// The program over a test terminal, a scratch directory and a fake Sway.
Harness :: struct {
	be:          tui.Test_Backend,
	app:         tui.App,
	xkb:         Xkb_Catalog,
	themes:      Cursor_Catalog,
	keyboard:    Settings(Keyboard_Settings),
	cursor:      Settings(Cursor_Settings),
	idle:        Settings(Idle_Settings),
	shell:       Shell,
	dir:         string,
	path:        string, // keyboard.conf
	cursor_path: string,
	idle_path:   string, // scripts/idle.conf
	theme_path:  string,
	running:     bool,
	refuse:      string, // Sway refuses commands containing this
	commands:    [dynamic]string,
}

@(private = "file")
harness_init :: proc(
	t: ^testing.T,
	h: ^Harness,
	conf := CONF,
	sway_runs := true,
) {
	dir, err := os.make_directory_temp("", "swaywzd-test-*", context.allocator)
	testing.expect_value(t, err, nil)
	h.dir = dir
	// The path is a link, which saving must keep.
	real := fmt.tprintf("%s/real.conf", dir)
	h.path = strings.concatenate({dir, "/keyboard.conf"})
	testing.expect_value(t, os.write_entire_file(real, conf), nil)
	testing.expect_value(t, os.symlink("real.conf", h.path), nil)
	h.cursor_path = strings.clone(conf_sibling_path(h.path, "cursor.conf"))

	idle_path := conf_sibling_path(h.path, "scripts/idle.conf")
	h.idle_path = strings.clone(idle_path)
	h.theme_path = strings.concatenate({dir, "/swaywzd/theme.conf"})

	xkb_catalog_parse(&h.xkb, strings.clone(LST))
	make_themes(t, dir)
	cursor_catalog_load(&h.themes, {fmt.tprintf("%s/icons", dir)})
	error := settings_load(&h.keyboard, KEYBOARD_KIND, h.path)
	testing.expect_value(t, error, "")
	error = settings_load(&h.cursor, CURSOR_KIND, h.cursor_path)
	testing.expect_value(t, error, "")
	error = settings_load(&h.idle, IDLE_KIND, h.idle_path)
	testing.expect_value(t, error, "")

	tui.test_backend_init(&h.be, 80, 25)
	tui.app_init(&h.app, tui.test_backend(&h.be))
	runner := Sway_Runner {
		data = h,
		run = proc(data: rawptr, command: string) -> string {
			h := (^Harness)(data)
			append(&h.commands, strings.clone(command))
			if h.refuse != "" && strings.contains(command, h.refuse) {
				return "refused"
			}
			return ""
		},
	}
	shell_init(
		&h.shell,
		&h.app,
		&h.xkb,
		&h.themes,
		h.keyboard,
		h.cursor,
		h.idle,
		sway_runs ? runner : {},
		strings.clone(h.theme_path, context.temp_allocator),
	)
	h.running = true
}

@(private = "file")
harness_destroy :: proc(h: ^Harness) {
	tui.app_destroy(&h.app)
	shell_destroy(&h.shell)
	settings_destroy(&h.keyboard)
	settings_destroy(&h.cursor)
	settings_destroy(&h.idle)
	xkb_catalog_destroy(&h.xkb)
	cursor_catalog_destroy(&h.themes)
	tui.test_backend_destroy(&h.be)
	os.remove_all(h.dir)
	delete(h.dir)
	delete(h.path)
	delete(h.cursor_path)
	delete(h.idle_path)
	delete(h.theme_path)
	clear_commands(h)
	delete(h.commands)
}

// The beginning of an Xcursor file with images of these sizes.
@(private = "file")
xcursor_file :: proc(sizes: []u32) -> []u8 {
	words := make([dynamic]u32, context.temp_allocator)
	append(&words, 0x72756358, 16, 0x10000, u32(len(sizes) + 1))
	append(&words, 0xfffe0001, 1, 0) // a comment, not an image
	for size in sizes {
		append(&words, 0xfffd0002, size, 0)
	}
	return slice.to_bytes(words[:])
}

// Themes "zeta" (Alpha: 24, 48) and "beta" (without a name, sizes unknown),
// a directory that is no cursor theme, and a default that means "zeta".
@(private = "file")
make_themes :: proc(t: ^testing.T, dir: string) {
	icons := fmt.tprintf("%s/icons", dir)
	for name in ([]string{"zeta/cursors", "beta/cursors", "other", "default"}) {
		path := fmt.tprintf("%s/%s", icons, name)
		testing.expect_value(t, os.make_directory_all(path), nil)
	}
	write :: proc(t: ^testing.T, dir, name: string, data: []u8) {
		path := fmt.tprintf("%s/%s", dir, name)
		testing.expect_value(t, os.write_entire_file(path, data), nil)
	}
	index := "[Icon Theme]\nName=Alpha\nName[de]=Anders\n"
	write(t, icons, "zeta/index.theme", transmute([]u8)index)
	data := xcursor_file({48, 24, 24})
	write(t, icons, "zeta/cursors/left_ptr", data)
	index = "[Icon Theme]\nInherits=missing, zeta\n"
	write(t, icons, "default/index.theme", transmute([]u8)index)
}

@(private = "file")
clear_commands :: proc(h: ^Harness) {
	for c in h.commands {
		delete(c)
	}
	clear(&h.commands)
}

// Type `keys` (one read each). A dialog blocks until it is closed, so keys
// that open one must be followed by the key that closes it.
@(private = "file")
press :: proc(h: ^Harness, keys: ..string) {
	for k in keys {
		tui.test_backend_feed(&h.be, k)
	}
	// Each step handles one event; a few more settle the rest.
	for _ in 0 ..< len(keys) * 4 + 4 {
		if h.running {
			h.running = shell_step(&h.shell, 0)
		}
	}
}

@(private = "file")
expect_layouts :: proc(
	t: ^testing.T,
	h: ^Harness,
	want: string,
	loc := #caller_location,
) {
	got := make([dynamic]string, context.temp_allocator)
	for l in sa.slice(&h.shell.keyboard.current.layouts) {
		append(&got, layout_text(l))
	}
	joined := strings.join(got[:], " ", context.temp_allocator)
	testing.expect_value(t, joined, want, loc)
}

@(private = "file")
file_text :: proc(h: ^Harness) -> string {
	data, _ := os.read_entire_file(h.path, context.temp_allocator)
	return string(data)
}

ENTER :: "\r"
ESC :: "\x1b"
UP :: "\x1b[A"
DOWN :: "\x1b[B"
TAB :: "\t"
DELETE :: "\x1b[3~"
F2 :: "\x1bOQ"
F3 :: "\x1bOR"
F4 :: "\x1bOS"
F5 :: "\x1b[15~"
F8 :: "\x1b[19~"
F10 :: "\x1b[21~"
CTRL_C :: "\x03"

@(test)
test_screen_edit_layouts :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)

	// Filter by name, ignoring case; Enter goes to the list, Enter adds.
	press(&h, "PHON", ENTER, ENTER)
	testing.expect_value(t, tui.list_model_len(&h.shell.keyboard.available), 1)
	expect_layouts(t, &h, "us by(ru) ru(phonetic)")
	testing.expect_value(t, h.shell.info.text, "Not saved")
	// A second time is refused with a message.
	press(&h, ENTER, ENTER)
	expect_layouts(t, &h, "us by(ru) ru(phonetic)")

	// The added layout is selected: move it up and down.
	press(&h, F3, F3, F3)
	expect_layouts(t, &h, "ru(phonetic) us by(ru)")
	press(&h, F4)
	expect_layouts(t, &h, "us ru(phonetic) by(ru)")
	press(&h, F8)
	expect_layouts(t, &h, "us by(ru)")
	testing.expect_value(t, h.shell.info.text, "")
	// Delete works in the list of chosen layouts; the last one stays.
	press(&h, TAB, DELETE, F8, ENTER)
	expect_layouts(t, &h, "us")
}

@(test)
test_screen_limit :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	// List: by, by(ru), us, fr, de, ru, ru(phonetic)
	press(&h, TAB, DOWN, DOWN, DOWN, ENTER, DOWN, ENTER)
	expect_layouts(t, &h, "us by(ru) fr de")
	press(&h, DOWN, ENTER, ENTER) // refused, close the message
	expect_layouts(t, &h, "us by(ru) fr de")
	testing.expect_value(t, tui.desktop_modal(h.app.desktop), nil)
}

@(test)
test_screen_try_and_discard :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	// Win+Space is selected at first: turn it off, turn Alt+Shift on.
	press(&h, TAB, TAB, TAB, ENTER, ENTER, DOWN, ENTER, F5)
	testing.expect_value(t, len(h.commands), 4)
	testing.expect_value(
		t,
		h.commands[3],
		`input type:keyboard xkb_options "compose:ralt,grp:alt_shift_toggle"`,
	)
	testing.expect_value(t, h.shell.info.text, "Trying, not saved")
	testing.expect_value(t, file_text(&h), CONF)

	clear_commands(&h)
	press(&h, F10, ESC) // cancel
	testing.expect(t, h.running)
	press(&h, CTRL_C, TAB, ENTER) // discard
	testing.expect(t, !h.running)
	testing.expect_value(t, len(h.commands), 4)
	testing.expect(t, strings.contains(h.commands[3], "win_space_toggle"))
	testing.expect_value(t, file_text(&h), CONF)
}

@(test)
test_screen_options :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	// The second group is the Compose key; Right Alt is in use.
	press(&h, TAB, TAB, TAB, DOWN)
	testing.expect_value(
		t,
		tui.list_model_current(&h.shell.keyboard.groups),
		"* Position of Compose key",
	)
	testing.expect_value(
		t,
		tui.list_model_current(&h.shell.keyboard.options),
		"[x] Right Alt",
	)
	testing.expect(
		t,
		strings.has_prefix(
			h.shell.keyboard.detail.text,
			"Right Alt [compose:ralt]",
		),
	)
	press(&h, ENTER, ENTER, DOWN, ENTER)
	_, _, options := keyboard_settings_values(&h.shell.keyboard.current)
	testing.expect_value(t, options, "grp:win_space_toggle,compose:menu")
}

@(test)
test_screen_unknown_options :: proc(t: ^testing.T) {
	h: Harness
	conf := "input type:keyboard xkb_options my:own,compose:ralt\n"
	harness_init(t, &h, conf)
	defer harness_destroy(&h)
	press(&h, TAB, TAB, TAB, DOWN, DOWN, DOWN)
	testing.expect_value(
		t,
		tui.list_model_current(&h.shell.keyboard.groups),
		"* Unknown options",
	)
	press(&h, ENTER, ENTER)
	testing.expect_value(
		t,
		tui.list_model_current(&h.shell.keyboard.options),
		"[ ] my:own",
	)
	_, _, options := keyboard_settings_values(&h.shell.keyboard.current)
	testing.expect_value(t, options, "compose:ralt")
}

@(test)
test_screen_save :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	press(&h, F4, F2)
	testing.expect_value(t, h.shell.info.text, "Saved")
	want, _ := strings.replace_all(
		CONF,
		"us,by",
		"by,us",
		context.temp_allocator,
	)
	want, _ = strings.replace_all(want, " ,ru", " ru,", context.temp_allocator)
	testing.expect_value(t, file_text(&h), want)
	_, link_error := os.read_link(h.path, context.temp_allocator)
	testing.expect_value(t, link_error, nil)
	press(&h, F10) // nothing to ask
	testing.expect(t, !h.running)
	testing.expect_value(t, len(h.commands), 4)
}

@(test)
test_screen_refused :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	h.refuse = `"by,us"`
	press(&h, F4, F2, ENTER)
	// Two commands up to the refused one, then four that restore.
	testing.expect_value(t, len(h.commands), 6)
	testing.expect_value(t, file_text(&h), CONF)
	testing.expect_value(t, h.shell.info.text, "Not saved")
}

@(test)
test_screen_notices :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	info := &h.shell.info
	press(&h, F2)
	testing.expect_value(t, info.text, "Nothing to save")
	press(&h, TAB)
	testing.expect_value(t, info.text, "")
	press(&h, F5)
	testing.expect_value(t, info.text, "Nothing to try")

	// Trying twice does not hide that the settings are not saved.
	press(&h, F4, F5, F5)
	testing.expect_value(t, info.text, "Trying, not saved")
	// Click "F2 Save" in the last line.
	press(&h, "\x1b[<0;3;25M", "\x1b[<0;3;25m")
	testing.expect_value(t, info.text, "Saved")
	press(&h, F3)
	testing.expect_value(t, info.text, "Not saved")

	h.refuse = `"us,by"`
	press(&h, F2, ENTER)
	testing.expect_value(t, info.text, "Not saved")
}

@(test)
test_include_check :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	config := fmt.tprintf("%s/config", h.dir)
	testing.expect(t, conf_is_included(h.path)) // no config
	testing.expect_value(t, os.write_entire_file(config, "set $a b\n"), nil)
	testing.expect(t, !conf_is_included(h.path))
	text := "set $a b\ninclude keyboard.conf\n"
	testing.expect_value(t, os.write_entire_file(config, text), nil)
	testing.expect(t, conf_is_included(h.path))
}

// ----------------------------------------------------------- cursor --

ALT_K :: "\x1bk"
ALT_M :: "\x1bm"
ALT_A :: "\x1ba"

@(private = "file")
cursor_text :: proc(h: ^Harness) -> string {
	data, _ := os.read_entire_file(h.cursor_path, context.temp_allocator)
	return string(data)
}

@(test)
test_xcursor_sizes :: proc(t: ^testing.T) {
	data := xcursor_file({48, 24, 24})
	sizes := xcursor_sizes(data, context.temp_allocator)
	testing.expect(t, slice.equal(sizes, []int{24, 48}))
	// Cut off, and something else.
	sizes = xcursor_sizes(data[:len(data) - 24], context.temp_allocator)
	testing.expect(t, slice.equal(sizes, []int{48}))
	testing.expect_value(t, len(xcursor_sizes(transmute([]u8)string(CONF))), 0)
}

@(test)
test_cursor_conf :: proc(t: ^testing.T) {
	Case :: struct {
		text:  string,
		theme: string,
		size:  int,
		want:  string, // after choosing "New One", 36
	}
	cases := []Case {
		{
			"",
			"default",
			24,
			"# Mouse cursor theme and size. Written by swaywzd.\n" +
			"seat * xcursor_theme \"New One\" 36\n",
		},
		{
			"# mine\nseat seat0 xcursor_theme breeze\n",
			"breeze",
			24,
			"# mine\nseat seat0 xcursor_theme \"New One\" 36\n",
		},
		{
			"seat * {\n\thide_cursor 100\n\txcursor_theme 'A B' 48\n}\n",
			"A B",
			48,
			"seat * {\n\thide_cursor 100\n" +
			"\txcursor_theme \"New One\" 36\n}\n",
		},
		{
			"seat other xcursor_theme x 10\n",
			"default",
			24,
			"seat other xcursor_theme x 10\n" +
			"seat * xcursor_theme \"New One\" 36\n",
		},
	}
	for c in cases {
		s, error := cursor_conf_parse(c.text)
		testing.expect_value(t, error, "")
		testing.expect_value(t, s, Cursor_Settings{c.theme, c.size})
		s = {"New One", 36}
		got := cursor_conf_render(c.text, &s)
		testing.expect_value(t, got, c.want)
		again, _ := cursor_conf_parse(got)
		testing.expect_value(t, again, s)
	}
	for value in ([]string{"$theme", "x $size", "x 0", "x big", ""}) {
		_, error := cursor_conf_parse(
			fmt.tprintf("seat * xcursor_theme %s\n", value),
		)
		testing.expectf(t, error != "", "%q was accepted", value)
	}
}

@(test)
test_cursor_themes :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	names := make([dynamic]string, context.temp_allocator)
	for theme in h.themes.themes {
		append(&names, fmt.tprintf("%s=%s", theme.code, theme.name))
	}
	testing.expect_value(
		t,
		strings.join(names[:], "|", context.temp_allocator),
		"default=System default, now Alpha|zeta=Alpha|beta=beta",
	)
	testing.expect(t, slice.equal(h.themes.themes[0].sizes, []int{24, 48}))
	testing.expect(t, len(h.themes.themes[2].sizes) > 2)
}

@(test)
test_cursor_try_and_save :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	// Nothing changed: no commands, no file.
	press(&h, F5, F2)
	testing.expect_value(t, len(h.commands), 0)
	testing.expect(t, !os.exists(h.cursor_path))

	// Enter tries the selected theme, then a size.
	press(&h, ALT_M, DOWN, ENTER)
	testing.expect_value(t, len(h.commands), 1)
	testing.expect_value(t, h.commands[0], `seat * xcursor_theme "zeta" 24`)
	testing.expect_value(t, h.shell.info.text, "Trying, not saved")
	press(&h, TAB, DOWN)
	testing.expect_value(t, h.shell.info.text, "Not saved")
	press(&h, ENTER)
	testing.expect_value(t, h.commands[1], `seat * xcursor_theme "zeta" 48`)

	// Saving from the other tab saves both, without repeating the commands.
	clear_commands(&h)
	press(&h, ALT_K, F4, F2)
	testing.expect_value(t, len(h.commands), 4)
	testing.expect(t, strings.contains(file_text(&h), "xkb_layout by,us"))
	testing.expect(
		t,
		strings.has_suffix(
			cursor_text(&h),
			"\nseat * xcursor_theme zeta 48\n",
		),
	)
	testing.expect_value(t, h.shell.info.text, "Saved")
	press(&h, F10)
	testing.expect(t, !h.running)
	testing.expect_value(t, len(h.commands), 4)
}

@(test)
test_cursor_discard :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	press(&h, ALT_M, DOWN, ENTER, F10, TAB, ENTER)
	testing.expect(t, !h.running)
	testing.expect_value(t, len(h.commands), 2)
	testing.expect_value(t, h.commands[1], `seat * xcursor_theme "default" 24`)
	testing.expect(t, !os.exists(h.cursor_path))
}

@(test)
test_cursor_refused :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	h.refuse = "zeta"
	// The keyboard is saved even though the cursor is refused.
	press(&h, F4, ALT_M, DOWN, F2, ENTER)
	testing.expect(t, strings.contains(file_text(&h), "xkb_layout by,us"))
	testing.expect(t, !os.exists(h.cursor_path))
	testing.expect_value(t, len(h.commands), 6)
	testing.expect_value(t, h.shell.info.text, "Not saved")
}

@(test)
test_cursor_sizes_shown :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	s := &h.shell.cursor
	// Size 96 of "beta" stays chosen in "zeta", which lacks it.
	press(&h, ALT_M, DOWN, DOWN, TAB, "\x1b[F", "\x1b[Z", UP)
	testing.expect_value(t, s.current, Cursor_Settings{"zeta", 96})
	testing.expect_value(
		t,
		tui.list_model_current(&s.sizes),
		"96  not in this theme",
	)
}

@(test)
test_cursor_not_installed :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	s: Cursor_Screen
	page := cursor_screen_init(
		&s,
		&h.themes,
		{current = {"gone", 30}, saved = {"gone", 30}},
	)
	defer cursor_screen_destroy(&s)
	defer tui.widget_destroy(page)
	cursor_screen_handle(&s)
	testing.expect_value(t, s.current, Cursor_Settings{"gone", 30})
	testing.expect_value(
		t,
		tui.list_model_current(&s.themes),
		"Not installed [gone]",
	)
	testing.expect(t, strings.contains(s.note.text, "not installed"))
}

@(test)
test_save_without_sway :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h, sway_runs = false)
	defer harness_destroy(&h)
	press(&h, F4, F2, F10)
	testing.expect(t, !h.running)
	testing.expect(t, strings.contains(file_text(&h), "xkb_layout by,us"))
}

// ------------------------------------------------------------- power --

ALT_P :: "\x1bp"

@(private = "file")
idle_text :: proc(h: ^Harness) -> string {
	data, _ := os.read_entire_file(h.idle_path, context.temp_allocator)
	return string(data)
}

@(test)
test_idle_conf :: proc(t: ^testing.T) {
	s, error := idle_conf_parse("")
	testing.expect_value(t, error, "")
	testing.expect_value(t, s, IDLE_DEFAULT)

	text := "# mine\nlock 300 # five minutes\nother 1\nac_suspend off\n"
	s, error = idle_conf_parse(text)
	testing.expect_value(t, error, "")
	testing.expect_value(t, s[.Lock], 300)
	s[.Lock], s[.AC_Suspend] = 0, 1800
	got := idle_conf_render(text, &s)
	testing.expect_value(
		t,
		got,
		"# mine\nlock off # five minutes\nother 1\nac_suspend 1800\n" +
		"battery_screen_off 600\nbattery_suspend 900\n" +
		"ac_screen_off 900\nlocked_screen_off off\n",
	)
	again, _ := idle_conf_parse(got)
	testing.expect_value(t, again, s)

	for line in ([]string{"lock", "lock -1", "lock 5m", "lock 1 2"}) {
		_, error = idle_conf_parse(line)
		testing.expectf(t, error != "", "%q was accepted", line)
	}
	commands := sway_idle_commands(&s)
	testing.expect_value(t, len(commands), 1)
	testing.expect_value(
		t,
		commands[0],
		"exec ~/.config/sway/scripts/idle-power.sh start " +
		"battery_screen_off=600 battery_suspend=900 ac_screen_off=900 " +
		"ac_suspend=1800 lock=off locked_screen_off=off",
	)
}

@(test)
test_idle_try_and_save :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	// The first box: Up changes 10 min to 5 min without trying.
	press(&h, ALT_P, UP)
	testing.expect_value(t, h.shell.power.current[.Battery_Screen_Off], 300)
	testing.expect_value(t, len(h.commands), 0)
	press(&h, F5)
	testing.expect_value(t, len(h.commands), 1)
	testing.expect(
		t,
		strings.contains(h.commands[0], " battery_screen_off=300 "),
	)
	// Choosing in the list tries it.
	press(&h, ENTER, DOWN, DOWN, DOWN, ENTER)
	testing.expect_value(t, len(h.commands), 2)
	testing.expect(
		t,
		strings.contains(h.commands[1], " battery_screen_off=1200 "),
	)
	testing.expect(t, !os.exists(h.idle_path))

	// The directory is made when saving.
	press(&h, F2)
	testing.expect(
		t,
		strings.contains(idle_text(&h), "\nbattery_screen_off 1200\n"),
	)
	testing.expect_value(t, h.shell.info.text, "Saved")
	press(&h, F10)
	testing.expect(t, !h.running)
	testing.expect_value(t, len(h.commands), 2)
}

@(test)
test_idle_discard :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	press(&h, ALT_P, ENTER, DOWN, ENTER, F10, TAB, ENTER)
	testing.expect(t, !h.running)
	testing.expect_value(t, len(h.commands), 2)
	testing.expect(
		t,
		strings.contains(h.commands[1], " battery_screen_off=600 "),
	)
	testing.expect(t, !os.exists(h.idle_path))
}

@(test)
test_idle_other_time :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	s: Idle_Screen
	settings := IDLE_DEFAULT
	settings[.Lock] = 45
	page := idle_screen_init(
		&s,
		{path = h.idle_path, current = settings, saved = settings},
	)
	defer idle_screen_destroy(&s)
	defer tui.widget_destroy(page)
	idle_screen_handle(&s)
	testing.expect_value(t, s.current, settings)
	testing.expect_value(
		t,
		tui.list_model_current(s.combos[.Lock].model),
		"45 s",
	)
	testing.expect(t, strings.contains(s.note.text, "not installed"))
}

@(test)
test_idle_hint :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	testing.expect_value(
		t,
		os.make_directory_all(fmt.tprintf("%s/scripts", h.dir)),
		nil,
	)
	testing.expect_value(t, idle_conf_hint(h.idle_path), "") // no config
	config := fmt.tprintf("%s/config", h.dir)
	text := "# exec idle-power.sh start\n"
	testing.expect_value(t, os.write_entire_file(config, text), nil)
	testing.expect(t, idle_conf_hint(h.idle_path) != "")
	text = "set $i ~/.config/sway/scripts/idle-power.sh\nexec $i start\n"
	testing.expect_value(t, os.write_entire_file(config, text), nil)
	testing.expect_value(t, idle_conf_hint(h.idle_path), "")
}

@(test)
theme_file :: proc(t: ^testing.T) {
	dir, err := os.make_directory_temp("", "swaywzd-test-*", context.allocator)
	testing.expect_value(t, err, nil)
	defer delete(dir)
	defer os.remove_all(dir)
	path := fmt.tprintf("%s/swaywzd/theme.conf", dir)

	testing.expect_value(t, theme_load(path), 0) // no file
	testing.expect_value(t, theme_load(""), 0)
	for make_theme, i in tui.BUILTIN_THEMES {
		testing.expect_value(t, theme_save(path, make_theme().name), "")
		testing.expect_value(t, theme_load(path), i)
	}
	testing.expect_value(t, theme_save(path, "No such theme"), "")
	testing.expect_value(t, theme_load(path), 0)
}

@(test)
theme_is_applied_saved_and_restored :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	themes := tui.BUILTIN_THEMES
	first, second := themes[0]().name, themes[1]().name
	testing.expect_value(t, tui.app_theme(&h.app).name, first)

	press(&h, ALT_A, DOWN)
	testing.expect_value(t, tui.app_theme(&h.app).name, first)
	testing.expect_value(t, h.shell.info.text, "Not saved")
	press(&h, F5)
	testing.expect_value(t, tui.app_theme(&h.app).name, second)
	testing.expect_value(t, h.shell.info.text, "Trying, not saved")
	testing.expect(t, !os.exists(h.theme_path))
	press(&h, F2)
	testing.expect_value(t, h.shell.info.text, "Saved")
	testing.expect_value(t, len(h.commands), 0)
	data, _ := os.read_entire_file(h.theme_path, context.temp_allocator)
	want := fmt.tprintf("theme %s\n", second)
	testing.expect_value(t, string(data), want)

	// As at the next start.
	app: tui.App
	be: tui.Test_Backend
	tui.test_backend_init(&be, 80, 25)
	defer tui.test_backend_destroy(&be)
	tui.app_init(&app, tui.test_backend(&be))
	screen: Theme_Screen
	defer theme_screen_destroy(&screen)
	defer tui.app_destroy(&app)
	page := theme_screen_init(&screen, &app, h.theme_path)
	tui.desktop_set_root(app.desktop, page)
	testing.expect_value(t, tui.app_theme(&app).name, second)
	testing.expect_value(t, screen.themes.selected, 1)

	press(&h, F10) // nothing to ask
	testing.expect(t, !h.running)
}

@(test)
theme_that_cannot_be_saved :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	// A file where the directory should be.
	blocker := fmt.tprintf("%s/swaywzd", h.dir)
	testing.expect_value(t, os.write_entire_file(blocker, ""), nil)

	press(&h, ALT_A, DOWN, F2, ENTER) // close the message
	testing.expect_value(t, tui.desktop_modal(h.app.desktop), nil)
	themes := tui.BUILTIN_THEMES
	testing.expect_value(t, tui.app_theme(&h.app).name, themes[1]().name)
	testing.expect_value(t, h.shell.info.text, "Trying, not saved")
	testing.expect(t, theme_screen_unsaved(&h.shell.theme))
}

@(test)
theme_tried_and_discarded :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	themes := tui.BUILTIN_THEMES
	press(&h, ALT_A, DOWN, ENTER)
	testing.expect_value(t, tui.app_theme(&h.app).name, themes[1]().name)
	press(&h, F10, ESC) // asks: cancel
	testing.expect(t, h.running)
	press(&h, F10, TAB, ENTER) // discard
	testing.expect(t, !h.running)
	testing.expect(t, !os.exists(h.theme_path))
}

@(test)
theme_tried_without_sway :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h, sway_runs = false)
	defer harness_destroy(&h)
	themes := tui.BUILTIN_THEMES
	press(&h, ALT_A, DOWN, F5)
	testing.expect_value(t, tui.app_theme(&h.app).name, themes[1]().name)
	testing.expect_value(t, tui.desktop_modal(h.app.desktop), nil)
}
