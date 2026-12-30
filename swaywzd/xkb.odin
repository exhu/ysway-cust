package main

// The layouts and layout-switching options known to XKB, read from the
// plain-text list that comes with xkeyboard-config.

import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"

XKB_DEFAULT_ROOT :: "/usr/share/X11/xkb"
SWITCH_PREFIX :: "grp:"

Xkb_Layout :: struct {
	using layout: Layout,
	name:         string,
}

Xkb_Option :: struct {
	code: string,
	name: string,
}

// All strings point into `text`, except unescaped names in `unescaped`.
Xkb_Catalog :: struct {
	text:      string,
	unescaped: [dynamic]string,
	layouts:   [dynamic]Xkb_Layout, // each layout, then its variants
	switches:  [dynamic]Xkb_Option,
}

// Returns an error message (temp allocated), "" on success.
xkb_catalog_load :: proc(c: ^Xkb_Catalog) -> string {
	root := os.get_env("XKB_CONFIG_ROOT", context.temp_allocator)
	if root == "" {
		root = XKB_DEFAULT_ROOT
	}
	path := fmt.tprintf("%s/rules/evdev.lst", root)
	data, err := os.read_entire_file(path, context.allocator)
	if err != nil {
		return fmt.tprintf("cannot read %s: %s", path, os.error_string(err))
	}
	xkb_catalog_parse(c, string(data))
	if len(c.layouts) == 0 {
		return fmt.tprintf("no keyboard layouts found in %s", path)
	}
	return ""
}

// Takes ownership of `text`.
xkb_catalog_parse :: proc(c: ^Xkb_Catalog, text: string) {
	c.text = text
	variants := make([dynamic]Xkb_Layout, context.temp_allocator)
	parents := make([dynamic]Xkb_Layout, context.temp_allocator)
	section: string
	rest := text
	for raw in strings.split_lines_iterator(&rest) {
		line := strings.trim_space(raw)
		if strings.has_prefix(line, "!") {
			section = strings.trim_space(line[1:])
			continue
		}
		gap := strings.index_any(line, " \t")
		if gap < 0 {
			continue
		}
		code := line[:gap]
		name := strings.trim_space(line[gap:])
		switch section {
		case "layout":
			name = xkb_unescape(c, name)
			append(&parents, Xkb_Layout{{code, ""}, name})
		case "variant":
			// "ru   by: Russian (Belarus)"
			colon := strings.index(name, ":")
			if colon < 0 {
				continue
			}
			parent := name[:colon]
			name = xkb_unescape(c, strings.trim_space(name[colon + 1:]))
			append(&variants, Xkb_Layout{{parent, code}, name})
		case "option":
			if strings.has_prefix(code, SWITCH_PREFIX) {
				append(&c.switches, Xkb_Option{code, xkb_unescape(c, name)})
			}
		}
	}
	slice.stable_sort_by(parents[:], proc(a, b: Xkb_Layout) -> bool {
		return a.name < b.name
	})
	for p in parents {
		append(&c.layouts, p)
		for v in variants {
			if v.code == p.code {
				append(&c.layouts, v)
			}
		}
	}
}

xkb_catalog_destroy :: proc(c: ^Xkb_Catalog) {
	for s in c.unescaped {
		delete(s)
	}
	delete(c.unescaped)
	delete(c.layouts)
	delete(c.switches)
	delete(c.text)
	c^ = {}
}

// The name of a layout, or "" if XKB does not list it.
xkb_layout_name :: proc(c: ^Xkb_Catalog, layout: Layout) -> string {
	for l in c.layouts {
		if l.layout == layout {
			return l.name
		}
	}
	return ""
}

// The list is generated from XML, and some names keep its escapes.
@(private = "file")
xkb_unescape :: proc(c: ^Xkb_Catalog, s: string) -> string {
	if !strings.contains(s, "&") {
		return s
	}
	t := s
	for pair in ([][2]string{{"&lt;", "<"}, {"&gt;", ">"}, {"&amp;", "&"}}) {
		t, _ = strings.replace_all(t, pair[0], pair[1], context.temp_allocator)
	}
	t = strings.clone(t)
	append(&c.unescaped, t)
	return t
}
