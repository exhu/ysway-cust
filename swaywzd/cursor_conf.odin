package main

// The mouse cursor settings and cursor.conf, which holds them in a line
// `seat * xcursor_theme <theme> [<size>]`.

import "core:fmt"
import "core:strconv"
import "core:strings"

// What Sway uses without such a line.
CURSOR_DEFAULT :: Cursor_Settings{"default", 24}

@(private = "file")
NAME :: "xcursor_theme"

@(private = "file")
HEADER :: "# Mouse cursor theme and size. Written by swaywzd.\n"

// "seat0" is the name of the only seat, unless the user made others.
@(private = "file")
SECTION :: Conf_Section{"seat", {"*", "seat0"}}

CURSOR_KIND :: Settings_Kind(Cursor_Settings) {
	equal    = cursor_settings_equal,
	parse    = cursor_conf_parse,
	render   = cursor_conf_render,
	commands = sway_cursor_commands,
	hint     = cursor_conf_hint,
}

cursor_conf_hint :: proc(path: string) -> string {
	return conf_include_hint(path, NAME)
}

Cursor_Settings :: struct {
	theme: string,
	size:  int,
}

cursor_settings_equal :: proc(a, b: ^Cursor_Settings) -> bool {
	return a^ == b^
}

// The settings in `text`; they point into it. Returns an error message (temp
// allocated), "" on success.
cursor_conf_parse :: proc(
	text: string,
) -> (
	s: Cursor_Settings,
	error: string,
) {
	s = CURSOR_DEFAULT
	state: Conf_State
	rest := text
	for raw in strings.split_lines_iterator(&rest) {
		line := conf_scan_line(&state, raw, SECTION)
		if line.kind != .Setting || line.name != NAME {
			continue
		}
		theme, size := split_theme(line.value)
		s = {theme, CURSOR_DEFAULT.size}
		ok := theme != "" && conf_value_is_plain(theme)
		if ok && size != "" {
			s.size, ok = strconv.parse_int(conf_unquote(size), 10)
			ok &&= s.size > 0
		}
		if !ok {
			error = fmt.tprintf("cannot edit %s %s", NAME, line.value)
			return
		}
	}
	return
}

// The theme may be quoted and then contain spaces.
@(private = "file")
split_theme :: proc(value: string) -> (theme, size: string) {
	if value != "" && (value[0] == '"' || value[0] == '\'') {
		if n := strings.index_byte(value[1:], value[0]); n >= 0 {
			return value[1:n + 1], strings.trim_space(value[n + 2:])
		}
	}
	return conf_next_word(value)
}

// `text` with the settings replaced, temp allocated.
cursor_conf_render :: proc(text: string, s: ^Cursor_Settings) -> string {
	quote := strings.contains_any(s.theme, " \t") ? `"` : ""
	setting := fmt.tprintf("%s %s%s%s %d", NAME, quote, s.theme, quote, s.size)

	b := strings.builder_make(context.temp_allocator)
	written := false
	state: Conf_State
	rest := text
	for raw in strings.split_lines_iterator(&rest) {
		line := conf_scan_line(&state, raw, SECTION)
		if line.kind == .Setting && line.name == NAME {
			fmt.sbprintf(&b, "%s%s\n", line.prefix, setting)
			written = true
		} else {
			fmt.sbprintf(&b, "%s\n", raw)
		}
	}
	if !written {
		if strings.builder_len(b) == 0 {
			strings.write_string(&b, HEADER)
		}
		fmt.sbprintf(&b, "seat * %s\n", setting)
	}
	return strings.to_string(b)
}
