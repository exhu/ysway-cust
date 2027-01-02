- move common config scripts called by sway to /common/scripts/internal
- gui that reminds key shortcuts (commont/scripts/ has script that dumps to stdout), wdisplays
- Make local customization possible without changing the repo: a way to unlink the configs from it, or an installer option that copies them instead of linking. Now the whole `~/.config/sway` is a link into the repo, so every local change (including what swaywzd saves to `keyboard.conf` and `cursor.conf`) shows up as a change in git.

## Test `debian/` on a clean Debian 13

A virtual machine is fine for most of it (turn on 3D acceleration). Battery, lid, brightness and Bluetooth need a real laptop.

Setup:

- [ ] Install Debian 13 with no desktop selected, only "standard system utilities". It starts in a text console.
- [ ] `sudo true` works. If not, see "Install" in `debian/debian.md`.
- [ ] `sudo apt install git`, then clone or copy this repo.

Installer:

- [ ] `./debian/debian-install-sway.sh` ends with "Done" and no config error.
- [ ] Run it again: it says "Already linked" and "Already installed" and makes no new `.bak-` files (`ls -d ~/.config/*.bak-* /etc/pam.d/*.bak-*`).
- [ ] It lists the interfaces from `/etc/network/interfaces`, and the network still works.
- [ ] `getent passwd "$USER"` still ends in `/bin/bash`.

Login and session:

- [ ] Log in as root on tty2 (Ctrl+Alt+F2; or log in as yourself and run `sudo -i`) and leave it open, in case the login change went wrong.
- [ ] On tty1, log out, log in and type `sway`: wallpaper, bar and tray appear.
- [ ] Super+Enter opens foot with fish. In foot, `echo $XDG_SESSION_TYPE` prints `wayland`.
- [ ] `busctl --user status org.freedesktop.secrets` shows a process, and no window asked for a keyring password.
- [ ] `ssh-add -l` says "The agent has no identities", not "Could not open a connection". Using a key with a passphrase asks for it in a window.
- [ ] `pkexec true` opens a password window.
- [ ] `systemctl --user --failed` lists nothing.

Automatic start (see `debian/debian.md`):

- [ ] Add the lines to `~/.profile` and log in on tty1: Sway starts by itself.
- [ ] With Sway running, press Ctrl+Alt+F2 or F3 and log in there: you get a plain shell, and `pgrep -xc sway` prints 1. Ctrl+Alt+F1 returns to Sway.
- [ ] Exit Sway with Super+Shift+E: the login prompt appears.

Desktop:

- [ ] Thunar (Super+Shift+F): a USB drive appears and opens, deleting moves to the trash, images have thumbnails.
- [ ] Volume keys show a popup and play a sound. Brightness keys work and never turn the screen black.
- [ ] Print, Shift+Print and Alt+Print save to `Pictures/Screenshots` and copy to the clipboard.
- [ ] Super+Escape locks, and your password unlocks. Super+Space switches the layout, and shortcuts still work in the Russian one.
- [ ] Super+Pause suspends, and the screen is locked after waking up.
- [ ] Tray icons are readable on their light background. If they are all light, remove that background in `debian/.config/waybar/style.css`.
- [ ] Move the network interface to NetworkManager as in "Network" in `debian/debian.md`; `nm-applet` then controls it.
- [ ] Install `chromium`, run the installer again, start it from Super+D: a saved login survives a new session, and screen sharing works.
