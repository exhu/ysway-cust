# Instructions for coding agents

Personal Sway (swaywm) install scripts and configs: shared files in `common/`, and one top-level directory per system.

## Where things go

- `tuxedo/`: everything for the TUXEDO laptop (TUXEDO OS 24.04, Plasma and SDDM), and only for it. Nothing specific to it goes anywhere else in the repo.
- `debian/`: everything for a minimal Debian 13 without a desktop or login manager, started from a text console. No KDE packages.
- `common/config/`: configs, Sway scripts and system files that are the same on every system, mirroring `~/.config` in `.config/` and `/etc` in `etc/`. Nothing here may depend on one system's setup.
- `scripts/`: tools that the user runs directly, on any system. Sway and the configs must work without them.
- `swaywzd/`: a TUI program in Odin that edits the Sway config (`keyboard.conf`, `cursor.conf` and `scripts/idle.conf` so far) and saves its own colour theme in `~/.config/swaywzd/theme.conf`. It uses the `ovisiotui` library in `../ovisiotui` and follows its code style. It works on every system, and the installers do not depend on it.
- Another OS or computer gets its own sibling directory with the same structure.
- The root holds only general files: `README.md`, `AGENTS.md`, `CLAUDE.md`, `TODO.md`.

Inside each system directory (`<system>` is `tuxedo` or `debian`). The config and system file rows apply to `common/config/` too:

| What | Where |
|---|---|
| Packages and setup steps | `<system>-install-sway.sh` |
| App configs | `.config/<app>/`, mirroring `~/.config` |
| Helper scripts used by Sway | `.config/sway/scripts/` |
| System files, copied to `/etc` by the installer | `etc/`, mirroring `/etc` |
| Explanations for the user | `<system>.md` |

## Rules

- The installers copy the configs from `common/config/` and their own directory into `~/.config`; their own file wins. Edit the repo files; they reach the live session only through `<system>-install-sway.sh --configs-only`.
- A new app config also needs a `copy_config` line in the installer. A file that a program saves user choices to also goes in the kept list in `install_file`.
- The installer must stay safe to re-run, and must back up existing files before replacing them.
- A file that is the same for both systems goes in `common/config/`. If only a part differs, keep the file there and move that part into each `.config/sway/system.conf`, which the common Sway config includes. Copy a whole file per system only when its format cannot include another file.
- A change in `common/` affects both systems: check it on both. When you change a file that each system has its own copy of, check whether the other needs it too.
- In `tuxedo/`, Plasma must keep working. Check whether a new package starts itself in every session (`/etc/xdg/autostart`, systemd user services, D-Bus services); if so, turn that off in `keep_plasma_clean`.
- Any change to packages, shortcuts or behaviour also updates that system's `<system>.md`, or both for a change in `common/`.
- Shortcuts on letter keys use `bindsym --to-code`, so they work in the Russian layout.
- Saved logins must work in Sway: a new system needs a Secret Service, its unlock at login, and an SSH agent. See "Setting up another system" in `README.md`.
- No passwords, tokens or other secrets in configs.

## Checks

```sh
for f in */*-install-sway.sh common/config/.config/sway/scripts/*.sh; do bash -n "$f" || echo "FAILED: $f"; done
python3 -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' scripts/list-shortcuts.py
# Validate each system's merged configs, as installed.
# On a system without Debian's wallpaper, an error about that file alone is expected
for s in tuxedo debian; do
    t=$(mktemp -d)
    cp -r common/config/.config/. "$s/.config/." "$t"
    WLR_BACKENDS=headless sway --validate --config "$t/sway/config"
    rm -r "$t"
done
make -C swaywzd fmt lines80 check test   # after changing swaywzd
```

## Git

- Ask before committing. Never push.
- No AI attribution in commit messages.
