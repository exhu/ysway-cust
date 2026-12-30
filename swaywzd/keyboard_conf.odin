package main

// The keyboard settings and the Sway config file that holds them. Only the
// xkb_layout, xkb_variant and xkb_options lines for `input type:keyboard` are
// read and changed; everything else in the file is kept.

import sa "core:container/small_array"
import "core:fmt"
import "core:os"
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
	"# Keyboard layouts and the shortcut that switches them. " +
	"Written by swaywzd.\n"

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

// ------------------------------------------------------------- lines --

@(private = "file")
Block_State :: enum {
	Outside,
	Header, // after `input type:keyboard`, with `{` on the next line
	Inside,
	Other_Block,
}

@(private = "file")
Line_Kind :: enum {
	Other,
	Setting, // one of XKB_KEYS for type:keyboard
	Block_End, // the `}` of an `input type:keyboard` block
}

@(private = "file")
Line :: struct {
	kind:   Line_Kind,
	key:    Xkb_Key,
	prefix: string, // everything before the key
	value:  string,
}

@(private = "file")
next_word :: proc(s: string) -> (word, rest: string) {
	t := strings.trim_left_space(s)
	end := strings.index_any(t, " \t")
	if end < 0 {
		return t, ""
	}
	return t[:end], strings.trim_left_space(t[end:])
}

@(private = "file")
unquote :: proc(s: string) -> string {
	n := len(s)
	if n >= 2 && s[0] == s[n - 1] && (s[0] == '"' || s[0] == '\'') {
		return s[1:n - 1]
	}
	return s
}

@(private = "file")
scan_line :: proc(state: ^Block_State, raw: string) -> (line: Line) {
	text := strings.trim_space(raw)
	if text == "" || text[0] == '#' {
		return
	}
	setting := text
	switch state^ {
	case .Header:
		state^ = text == "{" ? .Inside : .Outside
		return
	case .Other_Block:
		if text == "}" {
			state^ = .Outside
		}
		return
	case .Inside:
		if text == "}" {
			state^ = .Outside
			line.kind = .Block_End
			return
		}
	case .Outside:
		command, after := next_word(text)
		device, rest := next_word(after)
		if command != "input" || unquote(device) != "type:keyboard" {
			if strings.has_suffix(text, "{") {
				state^ = .Other_Block
			}
			return
		}
		switch rest {
		case "":
			state^ = .Header
			return
		case "{":
			state^ = .Inside
			return
		}
		setting = rest // input type:keyboard xkb_layout us
	}
	word, value := next_word(setting)
	for name, key in XKB_KEYS {
		if word == name {
			// `setting` is a part of `raw`, so its position gives the prefix.
			start := strings.index(raw, setting)
			return {.Setting, key, raw[:start], unquote(value)}
		}
	}
	return
}

// ------------------------------------------------------ parse, render --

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
	state: Block_State
	rest := text
	for raw in strings.split_lines_iterator(&rest) {
		if line := scan_line(&state, raw); line.kind == .Setting {
			values[line.key] = line.value
		}
	}
	for value, key in values {
		if !value_is_plain(value) {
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

// Only what XKB names consist of. This refuses Sway variables, whose value
// is unknown here, and quotes, which would break the commands sent to Sway.
@(private = "file")
value_is_plain :: proc(value: string) -> bool {
	for c in value {
		switch c {
		case 'a' ..= 'z', 'A' ..= 'Z', '0' ..= '9':
		case '_', '-', '+', '.', ':', ',', '(', ')', ' ', '\t':
		case:
			return false
		}
	}
	return true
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
	state: Block_State
	rest := text
	for raw in strings.split_lines_iterator(&rest) {
		line := scan_line(&state, raw)
		switch line.kind {
		case .Other:
			strings.write_string(&b, raw)
			strings.write_byte(&b, '\n')
		case .Block_End:
			insert_at = strings.builder_len(b)
			strings.write_string(&b, raw)
			strings.write_byte(&b, '\n')
		case .Setting:
			write_setting(&b, line.prefix, line.key, values[line.key])
			written += {line.key}
		}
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

// ------------------------------------------------------------- files --

// keyboard.conf next to Sway's config; "" if HOME is not set.
keyboard_conf_default_path :: proc(allocator := context.allocator) -> string {
	base := os.get_env("XDG_CONFIG_HOME", context.temp_allocator)
	if base == "" {
		home := os.get_env("HOME", context.temp_allocator)
		if home == "" {
			return ""
		}
		base = fmt.tprintf("%s/.config", home)
	}
	return strings.concatenate({base, "/sway/keyboard.conf"}, allocator)
}

// The file's text; "" if it does not exist. The error message is temp
// allocated, "" on success.
keyboard_conf_read :: proc(
	path: string,
	allocator := context.allocator,
) -> (
	text: string,
	error: string,
) {
	data, err := os.read_entire_file(path, allocator)
	if err == .Not_Exist {
		return "", ""
	}
	if err != nil {
		delete(data, allocator)
		error = fmt.tprintf("cannot read %s: %s", path, os.error_string(err))
		return "", error
	}
	return string(data), ""
}

// Write the settings into the file, keeping its other lines. The file is read
// again, so changes made to those lines meanwhile are kept too. Returns an
// error message (temp allocated), "" on success.
keyboard_conf_save :: proc(path: string, s: ^Keyboard_Settings) -> string {
	old, read_error := keyboard_conf_read(path, context.temp_allocator)
	if read_error != "" {
		return read_error
	}
	text := keyboard_conf_render(old, s)
	if text == old {
		return ""
	}
	// Rename over the real file: renaming over a link would replace the link.
	target := resolve_links(path)
	temp := fmt.tprintf("%s.swaywzd-tmp", target)
	err := os.write_entire_file(temp, text)
	if err == nil {
		err = os.rename(temp, target)
	}
	if err != nil {
		os.remove(temp)
		return fmt.tprintf("cannot write %s: %s", path, os.error_string(err))
	}
	return ""
}

// Follow `path` while it is a symbolic link; temp allocated.
@(private = "file")
resolve_links :: proc(path: string) -> string {
	p := path
	for _ in 0 ..< 40 {
		link, err := os.read_link(p, context.temp_allocator)
		if err != nil {
			break
		}
		slash := strings.last_index(p, "/")
		if strings.has_prefix(link, "/") || slash < 0 {
			p = link
		} else {
			p = fmt.tprintf("%s/%s", p[:slash], link)
		}
	}
	return p
}

// True if the Sway config in the same directory includes the file, or if
// there is no such config to check.
keyboard_conf_is_included :: proc(path: string) -> bool {
	slash := strings.last_index(path, "/")
	name := path[slash + 1:]
	config := fmt.tprintf("%sconfig", path[:slash + 1])
	data, err := os.read_entire_file(config, context.temp_allocator)
	if err != nil {
		return true
	}
	rest := string(data)
	for raw in strings.split_lines_iterator(&rest) {
		command, file := next_word(raw)
		if command == "include" && strings.contains(file, name) {
			return true
		}
	}
	return false
}
