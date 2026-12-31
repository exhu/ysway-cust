package main

// The installed cursor themes: directories with a "cursors" subdirectory.

import "base:runtime"
import "core:encoding/endian"
import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"

// Offered when a theme's own sizes are unknown.
@(private = "file")
COMMON_SIZES := []int{16, 24, 32, 36, 48, 64, 72, 96}

Cursor_Theme :: struct {
	code:  string, // the directory's name, used in configs
	name:  string,
	sizes: []int, // ascending
}

Cursor_Catalog :: struct {
	arena:  runtime.Arena, // holds everything below
	themes: []Cursor_Theme, // "default" first, the others by name
}

// Where Xcursor themes are, in order of preference; temp allocated.
cursor_theme_dirs :: proc() -> []string {
	home := os.get_env("HOME", context.temp_allocator)
	path := os.get_env("XCURSOR_PATH", context.temp_allocator)
	if path == "" {
		data := os.get_env("XDG_DATA_HOME", context.temp_allocator)
		if data == "" {
			data = "~/.local/share"
		}
		path = fmt.tprintf(
			"%s/icons:~/.icons:/usr/share/icons:/usr/share/pixmaps",
			data,
		)
	}
	dirs := strings.split(path, ":", context.temp_allocator)
	for &dir in dirs {
		if strings.has_prefix(dir, "~/") {
			dir = fmt.tprintf("%s%s", home, dir[1:])
		}
	}
	return dirs
}

cursor_catalog_load :: proc(c: ^Cursor_Catalog, dirs: []string) {
	_ = runtime.arena_init(&c.arena, 0, context.allocator)
	allocator := runtime.arena_allocator(&c.arena)
	themes := make([dynamic]Cursor_Theme, allocator)
	for dir in dirs {
		entries, _ := os.read_all_directory_by_path(
			dir,
			context.temp_allocator,
		)
		for entry in entries {
			root := fmt.tprintf("%s/%s", dir, entry.name)
			if entry.name == CURSOR_DEFAULT.theme ||
			   !conf_value_is_plain(entry.name) ||
			   find_theme(themes[:], entry.name) != nil ||
			   !os.is_directory(fmt.tprintf("%s/cursors", root)) {
				continue
			}
			name := index_value(root, "Name")
			theme := Cursor_Theme {
				code  = strings.clone(entry.name, allocator),
				name  = strings.clone(name, allocator),
				sizes = theme_sizes(root, allocator),
			}
			if name == "" {
				theme.name = theme.code
			}
			append(&themes, theme)
		}
	}
	slice.sort_by(themes[:], proc(a, b: Cursor_Theme) -> bool {
		return a.name != b.name ? a.name < b.name : a.code < b.code
	})
	inject_at(&themes, 0, default_theme(themes[:], dirs, allocator))
	c.themes = themes[:]
}

cursor_catalog_destroy :: proc(c: ^Cursor_Catalog) {
	runtime.arena_destroy(&c.arena)
	c^ = {}
}

// The theme with this code, or nil.
find_theme :: proc(themes: []Cursor_Theme, code: string) -> ^Cursor_Theme {
	for &theme in themes {
		if theme.code == code {
			return &theme
		}
	}
	return nil
}

// "default" usually only names another theme to use.
@(private = "file")
default_theme :: proc(
	themes: []Cursor_Theme,
	dirs: []string,
	allocator: runtime.Allocator,
) -> Cursor_Theme {
	theme := Cursor_Theme {
		code  = CURSOR_DEFAULT.theme,
		name  = "System default",
		sizes = COMMON_SIZES,
	}
	for dir in dirs {
		root := fmt.tprintf("%s/%s", dir, CURSOR_DEFAULT.theme)
		if os.is_directory(fmt.tprintf("%s/cursors", root)) {
			theme.sizes = theme_sizes(root, allocator)
			return theme
		}
		parents := index_value(root, "Inherits")
		for parent in strings.split_iterator(&parents, ",") {
			found := find_theme(themes, strings.trim_space(parent))
			if found != nil {
				theme.sizes = found.sizes
				theme.name = fmt.aprintf(
					"System default, now %s",
					found.name,
					allocator = allocator,
				)
				return theme
			}
		}
	}
	return theme
}

// The value of `key` in the theme's index.theme, "" if there is none; temp
// allocated.
@(private = "file")
index_value :: proc(root, key: string) -> string {
	path := fmt.tprintf("%s/index.theme", root)
	data, err := os.read_entire_file(path, context.temp_allocator)
	if err != nil {
		return ""
	}
	rest := string(data)
	for line in strings.split_lines_iterator(&rest) {
		equals := strings.index_byte(line, '=')
		if equals > 0 && strings.trim_space(line[:equals]) == key {
			return strings.trim_space(line[equals + 1:])
		}
	}
	return ""
}

@(private = "file")
theme_sizes :: proc(root: string, allocator: runtime.Allocator) -> []int {
	// The usual arrow, under its old and its new name.
	for name in ([]string{"left_ptr", "default"}) {
		file, err := os.open(fmt.tprintf("%s/cursors/%s", root, name))
		if err != nil {
			continue
		}
		defer os.close(file)
		// Enough for the table of contents, which is at the beginning.
		buf: [16 * 1024]u8
		n, _ := os.read(file, buf[:])
		if sizes := xcursor_sizes(buf[:n], allocator); len(sizes) > 0 {
			return sizes
		}
	}
	return COMMON_SIZES
}

// The image sizes in an Xcursor file, ascending and without repetitions; nil
// if it is not one. See man 3 Xcursor for the format: a header of 32-bit
// numbers (magic, header size, version, count), then `count` entries of type,
// size and position. An animation has many images of the same size.
xcursor_sizes :: proc(data: []u8, allocator := context.allocator) -> []int {
	IMAGE :: 0xfffd0002
	ENTRY :: 12
	if len(data) < 16 || string(data[:4]) != "Xcur" {
		return nil
	}
	header, _ := endian.get_u32(data[4:], .Little)
	count, _ := endian.get_u32(data[12:], .Little)
	found := make([dynamic]int, context.temp_allocator)
	for i in 0 ..< int(count) {
		at := int(header) + i * ENTRY
		if at + ENTRY > len(data) {
			break
		}
		type, _ := endian.get_u32(data[at:], .Little)
		size, _ := endian.get_u32(data[at + 4:], .Little)
		if type == IMAGE && !slice.contains(found[:], int(size)) {
			append(&found, int(size))
		}
	}
	slice.sort(found[:])
	return slice.clone(found[:], allocator)
}
