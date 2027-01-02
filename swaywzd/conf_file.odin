package main

// Reading and changing Sway config files. Each kind of settings reads and
// changes only its own lines, everything else in a file is kept.

import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"

// ------------------------------------------------------------- lines --

// Settings are given as `<command> <target> <name> <value>`, or in a block:
// `<command> <target> { <name> <value> ... }`, one per line.
Conf_Section :: struct {
	command: string,
	targets: [2]string, // any of them; "" if unused
}

Conf_State :: enum {
	Outside,
	Header, // after `<command> <target>`, with `{` on the next line
	Inside,
	Other_Block,
}

Conf_Line_Kind :: enum {
	Other,
	Setting,
	Block_End, // the `}` of a block of the section
}

Conf_Line :: struct {
	kind:   Conf_Line_Kind,
	prefix: string, // everything before the name
	name:   string,
	value:  string,
}

conf_next_word :: proc(s: string) -> (word, rest: string) {
	t := strings.trim_left_space(s)
	end := strings.index_any(t, " \t")
	if end < 0 {
		return t, ""
	}
	return t[:end], strings.trim_left_space(t[end:])
}

conf_unquote :: proc(s: string) -> string {
	n := len(s)
	if n >= 2 && s[0] == s[n - 1] && (s[0] == '"' || s[0] == '\'') {
		return s[1:n - 1]
	}
	return s
}

conf_scan_line :: proc(
	state: ^Conf_State,
	raw: string,
	section: Conf_Section,
) -> (
	line: Conf_Line,
) {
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
		command, after := conf_next_word(text)
		word, rest := conf_next_word(after)
		target := conf_unquote(word)
		targets := section.targets
		if command != section.command ||
		   target == "" ||
		   !slice.contains(targets[:], target) {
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
	// `setting` is the end of the trimmed line, so its length gives the
	// prefix.
	end := len(strings.trim_right_space(raw))
	line.kind = .Setting
	line.prefix = raw[:end - len(setting)]
	line.name, line.value = conf_next_word(setting)
	return
}

// Only what names of XKB and of cursor themes consist of. This refuses Sway
// variables, whose value is unknown here, and quotes, which would break the
// commands sent to Sway.
conf_value_is_plain :: proc(value: string) -> bool {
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

// ------------------------------------------------------------- files --

// `name` in Sway's config directory; "" if HOME is not set.
conf_default_path :: proc(
	name: string,
	allocator := context.allocator,
) -> string {
	base := os.get_env("XDG_CONFIG_HOME", context.temp_allocator)
	if base == "" {
		home := os.get_env("HOME", context.temp_allocator)
		if home == "" {
			return ""
		}
		base = fmt.tprintf("%s/.config", home)
	}
	return strings.concatenate({base, "/sway/", name}, allocator)
}

// `name` in the directory of `path`; temp allocated.
conf_sibling_path :: proc(path, name: string) -> string {
	slash := strings.last_index(path, "/")
	return fmt.tprintf("%s%s", path[:slash + 1], name)
}

// The file's text; "" if it does not exist. The error message is temp
// allocated, "" on success.
conf_read :: proc(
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

// Replace the file's text. Returns an error message (temp allocated), "" on
// success.
conf_write :: proc(path, text: string) -> string {
	// Rename over the real file: renaming over a link would replace the link.
	target := resolve_links(path)
	temp := fmt.tprintf("%s.swaywzd-tmp", target)
	err: os.Error
	dir := target[:max(strings.last_index(target, "/"), 0)]
	if dir != "" && !os.exists(dir) {
		err = os.make_directory_all(dir)
	}
	if err == nil {
		err = os.write_entire_file(temp, text)
	}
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
conf_is_included :: proc(path: string) -> bool {
	slash := strings.last_index(path, "/")
	name := path[slash + 1:]
	config := fmt.tprintf("%sconfig", path[:slash + 1])
	data, err := os.read_entire_file(config, context.temp_allocator)
	if err != nil {
		return true
	}
	rest := string(data)
	for raw in strings.split_lines_iterator(&rest) {
		command, file := conf_next_word(raw)
		if command == "include" && strings.contains(file, name) {
			return true
		}
	}
	return false
}

// The hint for a file that Sway's config must include, temp allocated; "" if
// it does. `lines` is what the config's own such lines are called.
conf_include_hint :: proc(path, lines: string) -> string {
	if conf_is_included(path) {
		return ""
	}
	return fmt.tprintf(
		"Saved, but Sway's config does not include this file. Add this " +
		"line to it, and remove its own %s lines if there are any:" +
		"\n\ninclude %s",
		lines,
		path[strings.last_index(path, "/") + 1:],
	)
}
