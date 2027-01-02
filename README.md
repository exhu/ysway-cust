My personal swaywm customization (configs, scripts, tools).

## TUXEDO OS 24.04 laptop

```sh
./tuxedo/tuxedo-install-sway.sh
```

Then log out and choose **Sway** on the login screen. Packages, shortcuts, configuration and how to undo it: [tuxedo/tuxedo.md](tuxedo/tuxedo.md).

## Minimal Debian 13

For a Debian installed without a desktop, which starts in a text console:

```sh
./debian/debian-install-sway.sh
```

Then log out, log in again and type `sway`. Packages, shortcuts, configuration, starting Sway automatically and how to undo it: [debian/debian.md](debian/debian.md).

## Where the configs are

- [`common/config/`](common/config): the configs and Sway scripts that all systems share. `.config/` is copied to `~/.config` and `etc/` to `/etc`.
- `tuxedo/` and `debian/`: each system's installer and documentation, and only what differs. The main one is `.config/sway/system.conf`, which the shared Sway config includes.

Each installer copies both. Where both have the same file, the system's own one is used.

## Why the power button and lid need sudo

Most configs here are copied to `~/.config`, which needs no root. The power button and lid are different: in Sway they are handled by `systemd-logind`, a system service that reads its settings only from system folders such as `/etc/systemd/`. The installer therefore uses sudo to copy `90-sway-power.conf` there ([the file](common/config/etc/systemd/logind.conf.d/90-sway-power.conf)). Until it has run, the power button shuts the laptop down instead of suspending it. After editing the file, run the installer again.

Plasma needs no sudo because it does not change the system settings. While you are logged in, its power service, PowerDevil, asks `systemd-logind` to leave the button and lid alone (an "inhibitor lock") and handles them itself, using settings from your home folder. Sway could do the same with `systemd-inhibit` and a key binding, but that needs a background process that must keep running, plus its own battery check for the lid. A system file is simpler.

## Free Pascal IDE in foot

`fp`, the Free Pascal text IDE, hangs with a blank screen in foot, although it works in Konsole. It does not recognise foot's `TERM=foot`. Start it with another value:

```sh
env TERM=xterm-256color fp
```

To make that permanent in fish:

```fish
alias --save fp 'env TERM=xterm-256color fp'
```

## Scripts

[`scripts/`](scripts) holds tools that you run yourself. Sway and the other customizations work without them, and the installers do not copy them. They work on any system with Sway and Python 3.

To list the shortcuts of the running Sway session:

```sh
./scripts/list-shortcuts.py
```

It shows the config Sway has loaded, so reload Sway to see your latest edits.

## swaywzd

A text interface for choosing keyboard layouts, the shortcut that switches them, the Compose key, other XKB options, the mouse cursor theme and size, and when to turn the screen off, lock and suspend. It has a choice of colour themes. Building it needs the Odin compiler: [swaywzd/README.md](swaywzd/README.md).

## Setting up another system

Give each OS or computer its own directory for what differs from `common/config/`, using `tuxedo/` as the example for a system with KDE Plasma, or `debian/` for one without a desktop. The TUXEDO setup borrows several things from Plasma. On a system without KDE, choose a replacement for each:

| Needed for | On TUXEDO (KDE) | Without KDE |
|---|---|---|
| Saved logins (Secret Service) | KWallet | `gnome-keyring`, or KeePassXC with its Secret Service option turned on |
| Unlocking them at login | `libpam-kwallet5`, plus `pam_kwallet_init` in the Sway config | The gnome-keyring PAM module (`libpam-gnome-keyring` on Debian and Ubuntu), in the PAM file of your login manager, or in `/etc/pam.d/login` for a text console. KeePassXC is unlocked by hand |
| Secrets for sandboxed apps, in `sway-portals.conf` | `org.freedesktop.impl.portal.Secret=kwallet` | `=gnome-keyring` |
| Chrome and Chromium | `--password-store=kwallet6` | `--password-store=gnome-libsecret` |
| SSH agent, `$with_env` in the Sway config | `gpg-agent` socket | Any one agent: `gpg-agent`, `ssh-agent`, or `gcr-ssh-agent` from GNOME. Set `SSH_AUTH_SOCK` to its socket |
| Admin password prompts | `polkit-kde-agent-1` | `mate-polkit` or `lxpolkit`, started from the Sway config |
| Login screen | SDDM | Any that offers Wayland sessions, such as `greetd` or GDM, or run `sway` from a text console |

Notes:

- **PAM module, for gnome-keyring:** the login manager's file in `/etc/pam.d/` (`login` for a text console) needs `auth optional pam_gnome_keyring.so` and `session optional pam_gnome_keyring.so auto_start`. Some distributions add these for you, but Debian does not for the text console. Keep a root shell open while editing PAM files, because a mistake can lock you out.
- **Run only one Secret Service.** If KWallet and gnome-keyring are both installed, turn one off.
- **Type your password at login.** Automatic or fingerprint login leaves the keyring locked.
- **Without any keyring**, some apps ask you to log in every time, and others save logins with little or no encryption. Tools that keep logins in files, such as Claude Code, are not affected.
- **Do not copy a Chrome profile between systems** and expect to stay logged in: its key is in the old system's keyring.
- **Check it works:** `busctl --user status org.freedesktop.secrets` should show a running process.
- **Also check** package names, the path of the polkit agent, the backlight device name in the Waybar config, and the display names and scale in the Sway config. All of these differ between systems.
