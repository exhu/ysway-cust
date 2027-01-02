package main

// One group of settings: what its file has, what the user chose and what
// Sway uses now. The same for every tab.

import "core:fmt"
import "core:strings"

// `T` is a plain value: copied with `=`. Its strings belong to the text the
// settings came from or to a catalog.
Settings_Kind :: struct($T: typeid) {
	equal:    proc(a, b: ^T) -> bool,
	parse:    proc(text: string) -> (T, string), // or an error message
	render:   proc(text: string, s: ^T) -> string, // `text` with `s` in it
	commands: proc(s: ^T) -> []string, // that make Sway use `s`
	// What is missing for Sway to use the file at `path`; "" if nothing.
	hint:     proc(path: string) -> string,
}

Settings :: struct($T: typeid) {
	kind:    Settings_Kind(T),
	path:    string,
	text:    string,
	saved:   T,
	current: T,
	live:    T,
}

// Returns an error message (temp allocated), "" on success. Destroy `s` in
// both cases.
settings_load :: proc(
	s: ^Settings($T),
	kind: Settings_Kind(T),
	path: string,
) -> string {
	s.kind = kind
	s.path = strings.clone(path)
	error: string
	s.text, error = conf_read(path)
	if error != "" {
		return error
	}
	s.saved, error = kind.parse(s.text)
	if error != "" {
		return fmt.tprintf("%s: %s", path, error)
	}
	s.current, s.live = s.saved, s.saved
	return ""
}

settings_destroy :: proc(s: ^Settings($T)) {
	delete(s.path)
	delete(s.text)
}

settings_unsaved :: proc(s: ^Settings($T)) -> bool {
	return !s.kind.equal(&s.current, &s.saved)
}

// True if Sway uses other settings than the chosen ones.
settings_untried :: proc(s: ^Settings($T)) -> bool {
	return !s.kind.equal(&s.current, &s.live)
}

// Make Sway use the chosen settings. If it refuses, go back to what it used
// before. Returns an error message (temp allocated), "" on success.
settings_try :: proc(s: ^Settings($T), r: Sway_Runner) -> string {
	return apply(s, r, s.current)
}

// Undo what was tried but not saved.
settings_undo :: proc(s: ^Settings($T), r: Sway_Runner) -> string {
	return apply(s, r, s.saved)
}

@(private = "file")
apply :: proc(s: ^Settings($T), r: Sway_Runner, wanted: T) -> string {
	to := wanted
	if s.kind.equal(&to, &s.live) {
		return ""
	}
	if r.run != nil {
		if error := sway_run(r, s.kind.commands(&to)); error != "" {
			if sway_run(r, s.kind.commands(&s.live)) != "" {
				return fmt.tprintf(
					"%s\n\nThe previous settings could not be restored " +
					"either.\nReload Sway to get the saved ones.",
					error,
				)
			}
			return error
		}
	}
	s.live = to
	return ""
}

// Write the chosen settings into the file, keeping its other lines. The file
// is read again, so changes made to those lines meanwhile are kept too.
// Returns an error message (temp allocated), "" on success.
settings_write :: proc(s: ^Settings($T)) -> string {
	old, read_error := conf_read(s.path, context.temp_allocator)
	if read_error != "" {
		return read_error
	}
	text := s.kind.render(old, &s.current)
	if text != old {
		if error := conf_write(s.path, text); error != "" {
			return error
		}
	}
	s.saved = s.current
	return ""
}
