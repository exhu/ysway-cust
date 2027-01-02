# swaywzd

A text interface for configuring Sway, written in Odin. So far it sets the keyboard layouts, the shortcut that switches them, the Compose key, other XKB options, the mouse cursor theme and size, and when to turn the screen off, lock and suspend; monitor settings may follow. Its own colour theme can be chosen too.

## Build

Needs a recent Odin compiler and the `ovisiotui` library in `../../ovisiotui`, next to this repo.

```sh
make            # build/release/swaywzd
make install    # copy it to ~/.local/bin
make help       # tests, debug builds, formatting
```

The Sway installers in this repo do not build it.

## Use

Run `swaywzd` in a terminal. It has four tabs: Keyboard, Mouse cursor, Power and Appearance.

| Key | What it does |
|---|---|
| Alt+K / Alt+M / Alt+P / Alt+A, Ctrl+Page Up / Page Down, mouse | Switch tabs |
| Tab, mouse | Move between the lists and boxes |
| F5 | Try: use the settings of all tabs now, without saving |
| F2 | Save: use the settings of all tabs now and write the files. The status line then says "Saved" |
| F10, Ctrl+C | Quit. Settings that were tried but not saved are undone |

If swaywzd is killed while you are trying settings, reload Sway to get the saved ones.

### Keyboard

| Key | What it does |
|---|---|
| Typing in Filter | Search languages and variants by name or code, such as `russian` or `by(ru)` |
| Enter in the available layouts | Add the layout (at most 4, a limit of XKB) |
| F3 / F4 | Move the selected layout up / down. The first one is used at login, and Sway shortcuts follow its keys, so it should be one with Latin letters |
| F8, or Delete in your layouts | Remove the selected layout |
| Enter in the options | Go to the options of that group: layout switching, Compose key, Caps Lock, Ctrl and all others that XKB has. `*` marks groups in use |
| Enter in the options of a group | Turn the option on or off. Several can be on, but swaywzd does not check whether they work together. The full name and code of the selected one are below the list |

### Mouse cursor

The selected theme and size are the setting; Enter or a double click tries them. "System default" is the theme that `/usr/share/icons/default` names. The sizes are those the theme has; for a size it lacks, Sway uses the nearest one.

Sway tells programs about the theme when they start, so open ones may keep the old cursor. GTK programs do not listen to Sway but have their own setting, which Plasma and GNOME use too. swaywzd leaves it alone; to change it, run for example:

```sh
gsettings set org.gnome.desktop.interface cursor-theme breeze_cursors
gsettings set org.gnome.desktop.interface cursor-size 36
```

### Power

| Key | What it does |
|---|---|
| Enter, Space, Down, click | Open the list of times |
| Enter or click in the list | Choose the time and try it |
| Up | Change to the previous time without trying it |

There are screen off and suspend times for battery and for AC power, and two for the lock screen: when to lock an idle session, and when to turn the screen off while it is locked. All count from the last key press or mouse movement. The screen is always locked before a suspend.

This tab needs the `idle-power.sh` script of this repo's Sway configs, which runs `swayidle`. Trying restarts it with the chosen times.

### Appearance

The colour theme of swaywzd itself, one of those built into `ovisiotui`. As on the other tabs, selecting one changes nothing yet: Enter or F5 tries it, and F2 saves it. Trying it does not need Sway. The default is Turbo Vision.

## What it changes

Three files in `~/.config/sway` and one of its own, and only a tab whose settings you changed is written:

- `keyboard.conf` (or the file given with `--config`): the `xkb_layout`, `xkb_variant` and `xkb_options` lines for `input type:keyboard`
- `cursor.conf` in the same directory: the `xcursor_theme` line for `seat *` or `seat seat0`
- `scripts/idle.conf` in the same directory: one `<key> <seconds or off>` line for each time
- `~/.config/swaywzd/theme.conf` (`$XDG_CONFIG_HOME` instead of `~/.config` if set): a `theme <name>` line. `--config` does not move it

Comments and other lines are kept, and so are options that XKB does not list; those are shown under "Unknown options".

Sway's own config must contain `include keyboard.conf` and `include cursor.conf`. The configs in this repo do, and they start `idle-power.sh`, which reads `idle.conf`. The installers copy the configs to `~/.config/sway`, so saving does not change this repo, and running them again keeps these three files.

The languages and options come from `/usr/share/X11/xkb/rules/evdev.lst`, part of the `xkb-data` package. Cursor themes are the directories with a `cursors` subdirectory in `$XCURSOR_PATH` or, without it, in `~/.local/share/icons`, `~/.icons`, `/usr/share/icons` and `/usr/share/pixmaps`.
