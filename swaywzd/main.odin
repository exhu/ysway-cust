// swaywzd: a text interface for configuring Sway.
package main

import tui "../../ovisiotui"
import "core:fmt"
import "core:os"

USAGE :: `Usage: swaywzd [--config FILE]

Choose keyboard layouts, the shortcut that switches them, the Compose key,
other XKB options, the mouse cursor, and when to turn the screen off, lock
and suspend in Sway. The colour theme of swaywzd itself is saved in
swaywzd/theme.conf in your config directory (~/.config).

  --config FILE  the file to edit, instead of keyboard.conf in Sway's
                 config directory (~/.config/sway); cursor.conf is taken
                 from the same directory and idle.conf from its scripts/
  --help         show this help`

main :: proc() {
	context.allocator = tui.memcheck_begin()
	// Returning from run (instead of exiting there) runs all its defers, and
	// the leak report needs main to return too.
	if message := run(os.args[1:]); message != "" {
		fmt.eprintln("swaywzd:", message)
		when !tui.TRACK_MEMORY {
			os.exit(1)
		}
	}
}

// Returns an error message (temp allocated), "" on success.
run :: proc(args: []string) -> string {
	path: string
	for i := 0; i < len(args); i += 1 {
		switch args[i] {
		case "--help", "-h":
			fmt.println(USAGE)
			return ""
		case "--config":
			i += 1
			if i == len(args) {
				return "--config needs a file name"
			}
			path = args[i]
		case:
			return fmt.tprintf("unknown argument %q; see --help", args[i])
		}
	}
	if path == "" {
		path = conf_default_path("keyboard.conf", context.temp_allocator)
		if path == "" {
			return "cannot find the config directory: HOME is not set"
		}
	}
	return shell_run(path, theme_conf_path(context.temp_allocator))
}
