#+test
package main

import tui "../../ovisiotui"
import sa "core:container/small_array"
import "core:fmt"
import "core:os"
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
		sway_keyboard_commands(&s),
		[4]string {
			`input type:keyboard xkb_variant ""`,
			`input type:keyboard xkb_layout "us,by"`,
			`input type:keyboard xkb_variant ",ru"`,
			`input type:keyboard xkb_options ` +
			`"compose:ralt,grp:win_space_toggle"`,
		},
	)
}

// ------------------------------------------------------------ screen --

// The screen over a test terminal, a scratch directory and a fake Sway.
Harness :: struct {
	be:       tui.Test_Backend,
	app:      tui.App,
	catalog:  Xkb_Catalog,
	screen:   Keyboard_Screen,
	dir:      string,
	path:     string,
	running:  bool,
	refuse:   string, // Sway refuses commands containing this
	commands: [dynamic]string,
}

@(private = "file")
harness_init :: proc(t: ^testing.T, h: ^Harness) {
	dir, err := os.make_directory_temp("", "swaywzd-test-*", context.allocator)
	testing.expect_value(t, err, nil)
	h.dir = dir
	// The path is a link, which saving must keep.
	real := fmt.tprintf("%s/real.conf", dir)
	h.path = strings.concatenate({dir, "/keyboard.conf"})
	testing.expect_value(t, os.write_entire_file(real, CONF), nil)
	testing.expect_value(t, os.symlink("real.conf", h.path), nil)

	xkb_catalog_parse(&h.catalog, strings.clone(LST))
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
	keyboard_screen_init(
		&h.screen,
		&h.app,
		&h.catalog,
		h.path,
		parse(t, CONF),
		runner,
	)
	h.running = true
}

@(private = "file")
harness_destroy :: proc(h: ^Harness) {
	tui.app_destroy(&h.app)
	keyboard_screen_destroy(&h.screen)
	xkb_catalog_destroy(&h.catalog)
	tui.test_backend_destroy(&h.be)
	os.remove_all(h.dir)
	delete(h.dir)
	delete(h.path)
	clear_commands(h)
	delete(h.commands)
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
			h.running = keyboard_screen_step(&h.screen, 0)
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
	for l in sa.slice(&h.screen.current.layouts) {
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
	testing.expect_value(t, tui.list_model_len(&h.screen.available), 1)
	expect_layouts(t, &h, "us by(ru) ru(phonetic)")
	testing.expect_value(t, h.screen.info.text, "Not saved")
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
	testing.expect_value(t, h.screen.info.text, "")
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
	testing.expect_value(t, h.screen.info.text, "Trying, not saved")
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
		tui.list_model_current(&h.screen.groups),
		"* Position of Compose key",
	)
	testing.expect_value(
		t,
		tui.list_model_current(&h.screen.options),
		"[x] Right Alt",
	)
	testing.expect(
		t,
		strings.has_prefix(h.screen.detail.text, "Right Alt [compose:ralt]"),
	)
	press(&h, ENTER, ENTER, DOWN, ENTER)
	_, _, options := keyboard_settings_values(&h.screen.current)
	testing.expect_value(t, options, "grp:win_space_toggle,compose:menu")
}

@(test)
test_screen_unknown_options :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	// Start over with an option that XKB does not list.
	tui.app_destroy(&h.app)
	keyboard_screen_destroy(&h.screen)
	h.app, h.screen = {}, {}
	tui.app_init(&h.app, tui.test_backend(&h.be))
	settings := parse(
		t,
		"input type:keyboard xkb_options my:own,compose:ralt\n",
	)
	keyboard_screen_init(&h.screen, &h.app, &h.catalog, h.path, settings, {})
	press(&h, TAB, TAB, TAB, DOWN, DOWN, DOWN)
	testing.expect_value(
		t,
		tui.list_model_current(&h.screen.groups),
		"* Unknown options",
	)
	press(&h, ENTER, ENTER)
	testing.expect_value(
		t,
		tui.list_model_current(&h.screen.options),
		"[ ] my:own",
	)
	_, _, options := keyboard_settings_values(&h.screen.current)
	testing.expect_value(t, options, "compose:ralt")
}

@(test)
test_screen_save :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	press(&h, F4, F2)
	testing.expect_value(t, h.screen.info.text, "")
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
	testing.expect_value(t, h.screen.info.text, "Not saved")
}

@(test)
test_include_check :: proc(t: ^testing.T) {
	h: Harness
	harness_init(t, &h)
	defer harness_destroy(&h)
	config := fmt.tprintf("%s/config", h.dir)
	testing.expect(t, keyboard_conf_is_included(h.path)) // no config
	testing.expect_value(t, os.write_entire_file(config, "set $a b\n"), nil)
	testing.expect(t, !keyboard_conf_is_included(h.path))
	text := "set $a b\ninclude keyboard.conf\n"
	testing.expect_value(t, os.write_entire_file(config, text), nil)
	testing.expect(t, keyboard_conf_is_included(h.path))
}

@(test)
test_wrap :: proc(t: ^testing.T) {
	testing.expect_value(t, wrap("aa bb cc\n\ndd", 5), "aa bb\ncc\n\ndd")
	testing.expect_value(t, wrap("a longword b", 4), "a\nlongword\nb")
}
