package main

// Changing the settings of the running Sway session.

import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"

// Runs one Sway command. Returns an error message (temp allocated), "" on
// success. Tests use their own.
Sway_Runner :: struct {
	run:  proc(data: rawptr, command: string) -> string,
	data: rawptr,
}

// The runner for the current session; `run` is nil if Sway is not running.
sway_runner :: proc() -> Sway_Runner {
	if swaymsg({"swaymsg", "-t", "get_version"}) != "" {
		return {}
	}
	return {run = proc(_: rawptr, command: string) -> string {
			return swaymsg({"swaymsg", "-p", "--", command})
		}}
}

@(private = "file")
swaymsg :: proc(command: []string) -> string {
	state, stdout, stderr, err := os.process_exec(
		{command = command},
		context.temp_allocator,
	)
	if err != nil {
		return fmt.tprintf("cannot run swaymsg: %s", os.error_string(err))
	}
	if state.exit_code == 0 {
		return ""
	}
	for output in ([]string{string(stderr), string(stdout)}) {
		if text := strings.trim_space(output); text != "" {
			return text
		}
	}
	return fmt.tprintf("swaymsg failed with code %d", state.exit_code)
}

// The commands that apply `s`, temp allocated. Sway builds a keymap after each
// one and refuses a variant the layout does not have, so the old variants are
// cleared before the layouts change. Values are quoted because a bare comma
// separates commands.
sway_keyboard_commands :: proc(s: ^Keyboard_Settings) -> []string {
	SET :: "input type:keyboard "
	layout, variant, options := keyboard_settings_values(s)
	commands := [?]string {
		SET + `xkb_variant ""`,
		fmt.tprintf(SET + `xkb_layout "%s"`, layout),
		fmt.tprintf(SET + `xkb_variant "%s"`, variant),
		fmt.tprintf(SET + `xkb_options "%s"`, options),
	}
	return slice.clone(commands[:], context.temp_allocator)
}

sway_cursor_commands :: proc(s: ^Cursor_Settings) -> []string {
	commands := make([]string, 1, context.temp_allocator)
	commands[0] = fmt.tprintf(`seat * xcursor_theme "%s" %d`, s.theme, s.size)
	return commands
}

// Stops at the first error and returns it (temp allocated), "" on success.
sway_run :: proc(r: Sway_Runner, commands: []string) -> string {
	for command in commands {
		if error := r.run(r.data, command); error != "" {
			return error
		}
	}
	return ""
}
