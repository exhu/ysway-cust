# Instructions for coding agents

Personal Sway (swaywm) install scripts and configs, one top-level directory per system.

## Where things go

- `tuxedo/`: everything for the TUXEDO laptop (TUXEDO OS 24.04, Plasma and SDDM), and only for it. Never put its configs or scripts anywhere else in the repo.
- `debian/`: everything for a minimal Debian 13 without a desktop or login manager, started from a text console. No KDE packages.
- `common/`: scripts that work on every system, in `common/scripts/`. Nothing here may depend on one system's setup.
- `swaywzd/`: a TUI program in Odin that edits the Sway config (`keyboard.conf`, `cursor.conf` and `scripts/idle.conf` so far). It uses the `ovisiotui` library in `../ovisiotui` and follows its code style. It works on every system, and the installers do not depend on it.
- Another OS or computer gets its own sibling directory with the same structure.
- The root holds only general files: `README.md`, `AGENTS.md`, `CLAUDE.md`, `TODO.md`.

Inside each system directory (`<system>` is `tuxedo` or `debian`):

| What | Where |
|---|---|
| Packages and setup steps | `<system>-install-sway.sh` |
| App configs | `.config/<app>/`, mirroring `~/.config` |
| Helper scripts used by Sway | `.config/sway/scripts/` |
| System files, copied to `/etc` by the installer | `etc/`, mirroring `/etc` |
| Explanations for the user | `<system>.md` |

## Rules

- The installers copy the configs into `~/.config`. Edit the repo files; they reach the live session only through `<system>-install-sway.sh --configs-only`.
- A new app config also needs a `copy_config` line in the installer. A file that a program saves user choices to also goes in the kept list in `install_file`.
- The installer must stay safe to re-run, and must back up existing files before replacing them.
- `tuxedo/` and `debian/` do not share files. When you change something that both have, check whether the other needs it too.
- In `tuxedo/`, Plasma must keep working. Check whether a new package starts itself in every session (`/etc/xdg/autostart`, systemd user services, D-Bus services); if so, turn that off in `keep_plasma_clean`.
- Any change to packages, shortcuts or behaviour also updates that system's `<system>.md`.
- Shortcuts on letter keys use `bindsym --to-code`, so they work in the Russian layout.
- Saved logins must work in Sway: a new system needs a Secret Service, its unlock at login, and an SSH agent. See "Setting up another system" in `README.md`.
- No passwords, tokens or other secrets in configs.

## Checks

```sh
for f in */*-install-sway.sh */.config/sway/scripts/*.sh; do bash -n "$f" || echo "FAILED: $f"; done
python3 -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' common/scripts/list-shortcuts.py
WLR_BACKENDS=headless sway --validate --config tuxedo/.config/sway/config
# On a system without Debian's wallpaper, an error about that file alone is expected
WLR_BACKENDS=headless sway --validate --config debian/.config/sway/config
make -C swaywzd fmt lines80 check test   # after changing swaywzd
```

## Git

- Ask before committing. Never push.
- No AI attribution in commit messages.
