package main

// The keyboard settings and keyboard.conf, which holds them. Only the
// xkb_layout, xkb_variant and xkb_options lines for `input type:keyboard` are
// read and changed; everything else in the file is kept.

import sa "core:container/small_array"
import "core:fmt"
import "core:slice"
import "core:strings"

MAX_LAYOUTS :: 4 // a limit of XKB
MAX_OPTIONS :: 128

Layout :: struct {
	code:    string,
	variant: string, // "" for the basic layout
}

// A plain value: copy with `=`, compare with keyboard_settings_equal. The
// strings belong to the XKB catalog or to the text the settings came from.
Keyboard_Settings :: struct {
	layouts: sa.Small_Array(MAX_LAYOUTS, Layout),
	options: sa.Small_Array(MAX_OPTIONS, string),
}

NEW_FILE_HEADER ::
	"# Keyboard layouts and XKB options. " + "Written by swaywzd.\n"

@(private = "file")
Xkb_Key :: enum {
	Layout,
	Variant,
	Options,
}

@(private = "file")
XKB_KEYS := [Xkb_Key]string {
	.Layout  = "xkb_layout",
	.Variant = "xkb_variant",
	.Options = "xkb_options",
}

@(private = "file")
SECTION :: Conf_Section{"input", {"type:keyboard", ""}}

KEYBOARD_KIND :: Settings_Kind(Keyboard_Settings) {
	equal    = keyboard_settings_equal,
	parse    = keyboard_conf_parse,
	render   = keyboard_conf_render,
	commands = sway_keyboard_commands,
	hint     = keyboard_conf_hint,
}

keyboard_conf_hint :: proc(path: string) -> string {
	return conf_include_hint(path, "xkb_")
}

// ---------------------------------------------------------- settings --

// Options are compared as sets: their order has no meaning.
keyboard_settings_equal :: proc(a, b: ^Keyboard_Settings) -> bool {
	if !slice.equal(sa.slice(&a.layouts), sa.slice(&b.layouts)) ||
	   sa.len(a.options) != sa.len(b.options) {
		return false
	}
	for option in sa.slice(&a.options) {
		if !slice.contains(sa.slice(&b.options), option) {
			return false
		}
	}
	return true
}

keyboard_settings_toggle_option :: proc(
	s: ^Keyboard_Settings,
	option: string,
) -> bool {
	i, found := slice.linear_search(sa.slice(&s.options), option)
	if found {
		sa.ordered_remove(&s.options, i)
		return true
	}
	return sa.append(&s.options, option)
}

// "us" or "by(ru)"; temp allocated.
layout_text :: proc(l: Layout) -> string {
	if l.variant == "" {
		return l.code
	}
	return fmt.tprintf("%s(%s)", l.code, l.variant)
}

// The comma-separated values as Sway expects them, temp allocated. The
// variants are "" when no layout has one.
keyboard_settings_values :: proc(
	s: ^Keyboard_Settings,
) -> (
	layout, variant, options: string,
) {
	codes, variants: [MAX_LAYOUTS]string
	has_variant := false
	n := sa.len(s.layouts)
	for l, i in sa.slice(&s.layouts) {
		codes[i], variants[i] = l.code, l.variant
		has_variant |= l.variant != ""
	}
	layout = strings.join(codes[:n], ",", context.temp_allocator)
	if has_variant {
		variant = strings.join(variants[:n], ",", context.temp_allocator)
	}
	options = strings.join(sa.slice(&s.options), ",", context.temp_allocator)
	return
}

// ------------------------------------------------------ parse, render --

@(private = "file")
xkb_key :: proc(line: Conf_Line) -> (key: Xkb_Key, ok: bool) {
	if line.kind != .Setting {
		return
	}
	for name, k in XKB_KEYS {
		if line.name == name {
			return k, true
		}
	}
	return
}

// The settings in `text`; they point into it. Without an xkb_layout line the
// layout is "us", which is also Sway's default. Returns an error message
// (temp allocated), "" on success.
keyboard_conf_parse :: proc(
	text: string,
) -> (
	s: Keyboard_Settings,
	error: string,
) {
	values: [Xkb_Key]string
	state: Conf_State
	rest := text
	for raw in strings.split_lines_iterator(&rest) {
		line := conf_scan_line(&state, raw, SECTION)
		if key, ok := xkb_key(line); ok {
			values[key] = conf_unquote(line.value)
		}
	}
	for value, key in values {
		if !conf_value_is_plain(value) {
			error = fmt.tprintf("cannot edit %s %s", XKB_KEYS[key], value)
			return
		}
	}

	layouts := values[.Layout]
	variants := values[.Variant]
	for code in strings.split_iterator(&layouts, ",") {
		l := Layout {
			code = strings.trim_space(code),
		}
		if v, ok := strings.split_iterator(&variants, ","); ok {
			l.variant = strings.trim_space(v)
		}
		// XKB also accepts the variant inside the layout: "by(ru)"
		open := strings.index(l.code, "(")
		if open > 0 && strings.has_suffix(l.code, ")") {
			if l.variant == "" {
				l.variant = l.code[open + 1:len(l.code) - 1]
			}
			l.code = l.code[:open]
		}
		if l.code == "" {
			continue
		}
		if !sa.append(&s.layouts, l) {
			error = fmt.tprintf("more than %d keyboard layouts", MAX_LAYOUTS)
			return
		}
	}
	if sa.len(s.layouts) == 0 {
		sa.append(&s.layouts, Layout{"us", ""})
	}

	options := values[.Options]
	for o in strings.split_iterator(&options, ",") {
		option := strings.trim_space(o)
		if option == "" || slice.contains(sa.slice(&s.options), option) {
			continue
		}
		if !sa.append(&s.options, option) {
			error = fmt.tprintf("more than %d XKB options", MAX_OPTIONS)
			return
		}
	}
	return
}

// `text` with the settings replaced, temp allocated.
keyboard_conf_render :: proc(text: string, s: ^Keyboard_Settings) -> string {
	values: [Xkb_Key]string
	values[.Layout], values[.Variant], values[.Options] =
		keyboard_settings_values(s)

	b := strings.builder_make(context.temp_allocator)
	written: bit_set[Xkb_Key]
	// Lines missing from the file go to the end of the last block.
	insert_at := -1
	state: Conf_State
	rest := text
	for raw in strings.split_lines_iterator(&rest) {
		line := conf_scan_line(&state, raw, SECTION)
		if key, ok := xkb_key(line); ok {
			write_setting(&b, line.prefix, key, values[key])
			written += {key}
			continue
		}
		if line.kind == .Block_End {
			insert_at = strings.builder_len(b)
		}
		strings.write_string(&b, raw)
		strings.write_byte(&b, '\n')
	}

	missing := strings.builder_make(context.temp_allocator)
	for value, key in values {
		if key not_in written && value != "" {
			write_setting(&missing, "    ", key, value)
		}
	}
	whole := strings.to_string(b)
	lines := strings.to_string(missing)
	if lines == "" {
		return whole
	}
	if insert_at >= 0 {
		head, tail := whole[:insert_at], whole[insert_at:]
		return fmt.tprintf("%s%s%s", head, lines, tail)
	}
	if whole == "" {
		whole = NEW_FILE_HEADER
	}
	return fmt.tprintf("%sinput type:keyboard {{\n%s}}\n", whole, lines)
}

@(private = "file")
write_setting :: proc(
	b: ^strings.Builder,
	prefix: string,
	key: Xkb_Key,
	value: string,
) {
	shown := value == "" ? `""` : value
	fmt.sbprintf(b, "%s%s %s\n", prefix, XKB_KEYS[key], shown)
}
