# swaywzd

A text interface for configuring Sway, written in Odin. So far it sets the keyboard layouts, the shortcut that switches them, the Compose key and other XKB options; monitor settings may follow.

## Build

Needs a recent Odin compiler and the `ovisiotui` library in `../../ovisiotui`, next to this repo.

```sh
make            # build/release/swaywzd
make install    # copy it to ~/.local/bin
make help       # tests, debug builds, formatting
```

The Sway installers in this repo do not build it.

## Use

Run `swaywzd` in a terminal.

| Key | What it does |
|---|---|
| Tab, mouse | Move between the lists |
| Typing in Filter | Search languages and variants by name or code, such as `russian` or `by(ru)` |
| Enter in the available layouts | Add the layout (at most 4, a limit of XKB) |
| F3 / F4 | Move the selected layout up / down. The first one is used at login, and Sway shortcuts follow its keys, so it should be one with Latin letters |
| F8, or Delete in your layouts | Remove the selected layout |
| Enter in the options | Go to the options of that group: layout switching, Compose key, Caps Lock, Ctrl and all others that XKB has. `*` marks groups in use |
| Enter in the options of a group | Turn the option on or off. Several can be on, but swaywzd does not check whether they work together. The full name and code of the selected one are below the list |
| F5 | Try: use the settings now, without saving |
| F2 | Save: use the settings now and write the file |
| F10, Ctrl+C | Quit. Settings that were tried but not saved are undone |

If swaywzd is killed while you are trying settings, reload Sway to get the saved ones.

## What it changes

Only `~/.config/sway/keyboard.conf` (or the file given with `--config`), and in it only the `xkb_layout`, `xkb_variant` and `xkb_options` lines for `input type:keyboard`. Comments and other lines are kept, and so are options that XKB does not list; those are shown under "Unknown options".

Sway's own config must contain `include keyboard.conf`. The configs in this repo do. Because `~/.config/sway` is a link into this repo, saving shows up in `git diff`.

The languages and options come from `/usr/share/X11/xkb/rules/evdev.lst`, part of the `xkb-data` package.
