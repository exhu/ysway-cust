package main

// The power tab: a combo box for each time. The chosen items are the
// settings.

import tui "../../ovisiotui"
import "core:fmt"
import "core:os"
import "core:slice"

// The times offered, in seconds.
@(private = "file")
TIMES := []int {
	0,
	30,
	60,
	120,
	180,
	300,
	600,
	900,
	1200,
	1800,
	2700,
	3600,
	5400,
	7200,
}

@(private = "file")
Row :: struct {
	key:   Idle_Key,
	label: string,
}

@(private = "file")
Group :: struct {
	title: string,
	rows:  []Row,
}

@(private = "file")
GROUPS := []Group {
	{
		"On battery",
		{
			{.Battery_Screen_Off, "Turn the screen off after"},
			{.Battery_Suspend, "Suspend after"},
		},
	},
	{
		"On AC power",
		{
			{.AC_Screen_Off, "Turn the screen off after"},
			{.AC_Suspend, "Suspend after"},
		},
	},
	{
		"Lock screen",
		{
			{.Lock, "Lock when idle after"},
			{.Locked_Screen_Off, "When locked, screen off after"},
		},
	},
}

@(private = "file")
LABEL_WIDTH :: 30

Idle_Screen :: struct {
	using settings: Settings(Idle_Settings),
	times:          [Idle_Key][dynamic]int, // the items of each combo box
	combos:         [Idle_Key]^tui.Combo_Box, // owned by the desktop
	note:           tui.Text_Model,
}

// `s` must not move afterwards: the widgets point to its models. Returns the
// page.
idle_screen_init :: proc(
	s: ^Idle_Screen,
	settings: Settings(Idle_Settings),
) -> ^tui.Widget {
	s.settings = settings
	tui.text_model_init(&s.note)
	page := tui.vbox(0)
	for group in GROUPS {
		rows := tui.vbox(0)
		for row in group.rows {
			line := tui.hbox(1)
			label := tui.new_label_text(
				fmt.tprintf("%-*s", LABEL_WIDTH, row.label),
			)
			tui.add(line, label)
			tui.add(line, new_time_box(s, row.key))
			tui.add(rows, line)
		}
		tui.add(page, tui.new_pane(group.title, rows))
	}
	note := tui.new_label(&s.note)
	tui.label_set_wrap(note, 4)
	tui.add(page, note)

	text :=
		"Choosing a time tries it. The screen is always locked before a " +
		"suspend."
	script := conf_sibling_path(s.path, "idle-power.sh")
	if !os.exists(script) {
		text = fmt.tprintf(
			"%s is not installed, so these times have no effect.",
			script,
		)
	}
	tui.text_model_set(&s.note, text)
	return page
}

// Destroy after the App, whose widgets use the model.
idle_screen_destroy :: proc(s: ^Idle_Screen) {
	tui.text_model_destroy(&s.note)
	for times in s.times {
		delete(times)
	}
}

// Take the settings from the combo boxes. Call after every event.
idle_screen_handle :: proc(s: ^Idle_Screen) {
	for combo, key in s.combos {
		s.current[key] = s.times[key][combo.model.selected]
	}
}

@(private = "file")
new_time_box :: proc(s: ^Idle_Screen, key: Idle_Key) -> ^tui.Combo_Box {
	append(&s.times[key], ..TIMES)
	// A time from the file that is not offered is kept.
	if !slice.contains(s.times[key][:], s.current[key]) {
		append(&s.times[key], s.current[key])
		slice.sort(s.times[key][:])
	}
	items := make([dynamic]string, context.temp_allocator)
	selected := 0
	for seconds, i in s.times[key] {
		append(&items, time_label(seconds))
		if seconds == s.current[key] {
			selected = i
		}
	}
	combo := tui.new_combo_box()
	combo.id = CMD_TRY
	tui.list_model_set_items(combo.model, items[:])
	tui.list_model_set_selected(combo.model, selected)
	s.combos[key] = combo
	return combo
}

// Temp allocated.
@(private = "file")
time_label :: proc(seconds: int) -> string {
	switch {
	case seconds == 0:
		return "Off"
	case seconds % 60 == 0:
		return fmt.tprintf("%d min", seconds / 60)
	}
	return fmt.tprintf("%d s", seconds)
}
