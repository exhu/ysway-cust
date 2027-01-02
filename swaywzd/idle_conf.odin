package main

// The screen off, suspend and lock times, and idle.conf, which holds them in
// lines `<key> <seconds or off>`. It is not a Sway config: the script
// idle-power.sh reads it.

import "core:fmt"
import "core:slice"
import "core:strconv"
import "core:strings"

Idle_Key :: enum {
	Battery_Screen_Off,
	Battery_Suspend,
	AC_Screen_Off,
	AC_Suspend,
	Lock,
	Locked_Screen_Off,
}

// Seconds without input; 0 is off.
Idle_Settings :: [Idle_Key]int

// What the script uses for lines the file lacks.
IDLE_DEFAULT :: Idle_Settings {
	.Battery_Screen_Off = 600,
	.Battery_Suspend    = 900,
	.AC_Screen_Off      = 900,
	.AC_Suspend         = 0,
	.Lock               = 0,
	.Locked_Screen_Off  = 0,
}

@(private = "file")
IDLE_KEYS := [Idle_Key]string {
	.Battery_Screen_Off = "battery_screen_off",
	.Battery_Suspend    = "battery_suspend",
	.AC_Screen_Off      = "ac_screen_off",
	.AC_Suspend         = "ac_suspend",
	.Lock               = "lock",
	.Locked_Screen_Off  = "locked_screen_off",
}

@(private = "file")
SCRIPT :: "~/.config/sway/scripts/idle-power.sh"

@(private = "file")
HEADER ::
	"# Screen off, suspend and lock times in seconds without input, or " +
	"\"off\".\n# Read by idle-power.sh. Written by swaywzd.\n"

@(private = "file")
MAX_SECONDS :: 9_999_999 // the script takes no longer numbers

IDLE_KIND :: Settings_Kind(Idle_Settings) {
	equal    = idle_settings_equal,
	parse    = idle_conf_parse,
	render   = idle_conf_render,
	commands = sway_idle_commands,
	hint     = idle_conf_hint,
}

idle_settings_equal :: proc(a, b: ^Idle_Settings) -> bool {
	return a^ == b^
}

// Returns an error message (temp allocated), "" on success.
idle_conf_parse :: proc(text: string) -> (s: Idle_Settings, error: string) {
	s = IDLE_DEFAULT
	rest := text
	for raw in strings.split_lines_iterator(&rest) {
		name, value, tail := split_line(raw)
		key, known := idle_key(name)
		if !known {
			continue
		}
		seconds, ok := parse_seconds(value)
		if !ok || (tail != "" && tail[0] != '#') {
			error = fmt.tprintf("cannot edit the line %s", raw)
			return
		}
		s[key] = seconds
	}
	return
}

// `text` with the settings replaced, temp allocated.
idle_conf_render :: proc(text: string, s: ^Idle_Settings) -> string {
	b := strings.builder_make(context.temp_allocator)
	written: bit_set[Idle_Key]
	rest := text
	for raw in strings.split_lines_iterator(&rest) {
		name, _, tail := split_line(raw)
		if key, known := idle_key(name); known {
			space := tail == "" ? "" : " "
			value := seconds_text(s[key])
			fmt.sbprintf(&b, "%s %s%s%s\n", name, value, space, tail)
			written += {key}
		} else {
			fmt.sbprintf(&b, "%s\n", raw)
		}
	}
	if strings.builder_len(b) == 0 {
		strings.write_string(&b, HEADER)
	}
	for name, key in IDLE_KEYS {
		if key not_in written {
			fmt.sbprintf(&b, "%s %s\n", name, seconds_text(s[key]))
		}
	}
	return strings.to_string(b)
}

// The command that makes the script use `s` instead of the file.
sway_idle_commands :: proc(s: ^Idle_Settings) -> []string {
	b := strings.builder_make(context.temp_allocator)
	fmt.sbprintf(&b, "exec %s start", SCRIPT)
	for name, key in IDLE_KEYS {
		fmt.sbprintf(&b, " %s=%s", name, seconds_text(s[key]))
	}
	commands := [?]string{strings.to_string(b)}
	return slice.clone(commands[:], context.temp_allocator)
}

// What is missing for Sway to use the file, temp allocated; "" if nothing.
idle_conf_hint :: proc(path: string) -> string {
	// The file is in scripts/, next to Sway's config.
	config := conf_sibling_path(path, "../config")
	data, error := conf_read(config, context.temp_allocator)
	if error != "" || data == "" {
		return ""
	}
	rest := data
	for raw in strings.split_lines_iterator(&rest) {
		line := strings.trim_space(raw)
		if !strings.has_prefix(line, "#") &&
		   strings.contains(line, "idle-power.sh") {
			return ""
		}
	}
	return fmt.tprintf(
		"Saved, but Sway's config does not start the script that reads this " +
		"file. Add this line to it, and remove its own swayidle lines if " +
		"there are any:\n\nexec %s start",
		SCRIPT,
	)
}

@(private = "file")
split_line :: proc(raw: string) -> (name, value, tail: string) {
	rest: string
	name, rest = conf_next_word(strings.trim_space(raw))
	value, tail = conf_next_word(rest)
	return
}

@(private = "file")
idle_key :: proc(name: string) -> (Idle_Key, bool) {
	for n, key in IDLE_KEYS {
		if n == name {
			return key, true
		}
	}
	return nil, false
}

@(private = "file")
parse_seconds :: proc(value: string) -> (int, bool) {
	if value == "off" {
		return 0, true
	}
	n, ok := strconv.parse_uint(value, 10)
	return int(n), ok && n <= MAX_SECONDS
}

@(private = "file")
seconds_text :: proc(seconds: int) -> string {
	return seconds == 0 ? "off" : fmt.tprintf("%d", seconds)
}
