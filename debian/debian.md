# Sway on a minimal Debian 13

A guide to what `debian-install-sway.sh` installs, how it is configured, and why.

Sway is a tiling window manager for Wayland: it arranges windows side by side and is driven mostly from the keyboard. It is only a window manager. The bar, app menu, notifications, lock screen and so on are separate small programs, which is why the package list is long.

This setup is for a Debian installed without a desktop. There is no graphical login screen: you log in on the text console and start Sway from there.

## Install

You need Debian 13 ("trixie") installed with no desktop selected, `sudo` working for your user, and `git`. If you gave root a password during the Debian installation, `sudo` is missing. Add it, then log out and back in:

```sh
su -c "apt-get install sudo && /usr/sbin/usermod -aG sudo $USER"
```

Then, as your normal user:

```sh
./debian/debian-install-sway.sh
```

It is safe to run again. No web browser is included; `sudo apt install firefox-esr` or `chromium` adds one. After installing Chrome or Chromium, run the installer again; see [Saved logins](#saved-logins-and-credentials).

## Start

Log out, log in on the text console and type:

```sh
sway
```

Super+Shift+E exits Sway and returns to the console.

The login shell stays bash. fish is used only inside the foot terminal.

### Start Sway automatically after login

The installer does not set this up. To turn it on, add these lines to the end of `~/.profile`, or of `~/.bash_profile` if you have that file, because bash then ignores `~/.profile`:

```sh
# Start Sway after login on the first console, unless it is already running
if [ "$(tty)" = /dev/tty1 ] && ! pgrep -u "$(id -u)" -x sway > /dev/null; then
    exec sway
fi
```

- **No second copy.** Only the first console (tty1) starts Sway. If you switch to another one while Sway is running, for example with Ctrl+Alt+F2, and log in there, you get a plain shell. The same goes for SSH. The `pgrep` check also covers tty1 if you started Sway by hand on another console. Ctrl+Alt+F1 brings you back to Sway.
- **Exiting Sway logs you out**, because `exec` replaces the shell with Sway.
- **If Sway does not start**, you return to the login prompt. Log in on tty2 with Ctrl+Alt+F2 to fix it.
- **To turn it off**, delete the lines.

## Packages

"Defaults" means there is no config file for it in this repo.

| Package | What it is and why it is here | Configured in |
|---|---|---|
| **Core** | | |
| `sway` | The window manager itself | `.config/sway/config` |
| `swaybg`, `sway-backgrounds` | Draws the desktop background; the picture itself, also used by the lock screen | sway config, `output * bg` |
| `swayidle` | Runs commands when you are inactive: screens off, lock and suspend | `.config/sway/scripts/idle-power.sh` |
| `swaylock` | The lock screen; type your login password and press Enter. It shows a ring with the keyboard layout, Caps Lock state and failed attempts | `.config/swaylock/config` |
| `xwayland` | Lets older X11 apps run in Sway | Defaults |
| `foot` | Terminal: small, fast, made for Wayland | `.config/foot/foot.ini` |
| `fish` | The shell that foot starts. The login shell is not changed | foot config, `shell` |
| `waybar` | The bar at the top: workspaces, status, tray | `.config/waybar/` |
| **Session and admin rights** | | |
| `libpam-systemd`, `dbus-user-session` | Let a user on the text console use the screen and keyboard, suspend, and run background services | Defaults |
| `polkitd`, `lxpolkit` | Decide who may do admin tasks, and show the password window when an app needs admin rights | sway config, startup programs |
| **Fonts and icons** | | |
| `fonts-noto-core`, `fonts-hack` | Fonts for the bar and lock screen, and for the terminal | n/a |
| `fonts-font-awesome` | The icons shown in Waybar | n/a |
| `adwaita-icon-theme`, `librsvg2-common` | Icons for Thunar and other apps, and SVG support to show them | n/a |
| **Menu and notifications** | | |
| `fuzzel` | The app menu. Super+D opens a search box; type part of an app name and press Enter | sway config, `$menu` |
| `mako-notifier` | mako shows notification popups. They disappear after 7 seconds, critical ones stay. Click a popup to dismiss it | `.config/mako/config` |
| `libnotify-bin` | The `notify-send` command, used by the screenshot and volume scripts | n/a |
| **Screenshots and clipboard** | | |
| `grim` | Takes the screenshot | `.config/sway/scripts/screenshot.sh` |
| `slurp` | Lets you select an area with the mouse | same script |
| `wl-clipboard` | Copies the image to the clipboard (`wl-copy`, `wl-paste`) | same script |
| `jq` | Reads Sway's window and monitor lists | the scripts |
| `xdg-user-dirs` | Creates the standard folders (Downloads, Pictures and so on) and tells the script where Pictures is | `~/.config/user-dirs.dirs` |
| **Brightness and sound** | | |
| `brightnessctl` | Changes screen brightness | `.config/sway/scripts/brightness.sh` |
| `brightness-udev` | Lets users in the `video` group change brightness without root. The installer adds you to the group | n/a |
| `playerctl` | Play, pause, next and previous for media players and browsers | sway config, key bindings |
| `pipewire-audio` | The sound system (PipeWire), including Bluetooth sound and `wpctl`, which changes volume | `.config/sway/scripts/volume.sh` |
| `rtkit` | Gives sound priority, so it does not stutter under load | Defaults |
| `pulseaudio-utils`, `sound-theme-freedesktop` | `paplay` and the sound it plays when the volume changes | same script |
| `pavucontrol` | Sound settings window: choose outputs, volume per app | Defaults |
| **Network and Bluetooth** | | |
| `network-manager`, `wpasupplicant`, `wireless-regdb` | Manages connections, with Wi-Fi support; see [Network](#network) | Defaults |
| `network-manager-gnome` | `nm-applet`, the Wi-Fi and VPN tray icon, plus a connection editor | Defaults |
| `blueman` | Bluetooth tray icon and device manager for pairing | Defaults |
| **Files** | | |
| `thunar` | File manager, from Xfce | sway config, `$files` |
| `gvfs`, `gvfs-backends`, `udisks2` | USB drives, trash and network folders in Thunar | Defaults |
| `tumbler`, `xfconf` | Thumbnails, and saving Thunar's settings | Defaults |
| **Monitors** | | |
| `wdisplays` | Visual tool to arrange monitors. Changes are temporary; see [Monitors](#monitors) | n/a |
| **Desktop integration** | | |
| `xdg-desktop-portal-wlr` | Screen sharing, for example in browser calls | `.config/xdg-desktop-portal/sway-portals.conf` |
| `xdg-desktop-portal-gtk` | File dialogs for sandboxed apps such as Flatpaks | same file |
| `xdg-utils` | Opens links and files in your default apps | Defaults |
| **Saved logins** | | |
| `gnome-keyring` | The password store. Also brings `gcr-ssh-agent`, the SSH agent | Defaults |
| `libpam-gnome-keyring` | Unlocks it with your login password | `/etc/pam.d/login` |

## Shortcuts

Super is the key with the logo. Shortcuts are tied to physical keys, so they also work while the Russian layout is active.

### Added or changed here

| Keys | Action | In default Sway |
|---|---|---|
| Super+D | App menu (fuzzel) | Same key, but opens `wmenu` |
| Super+Shift+F | File manager (Thunar) | Not used |
| Super+Escape | Lock the screen | No lock shortcut. Super+L is taken by "focus right" |
| Super+Pause | Suspend (sleep), on battery and on mains; locks the screen first | Not used |
| Super+Space | Switch keyboard layout | Switches focus between tiled and floating windows |
| Super+Tab | Switch focus between tiled and floating windows | Not used |
| Volume up / down / mute | Change volume by 5%, up to 100%; mute. Shows the level and plays a sound at that level | Not set |
| Microphone mute | Mute the microphone | Not set |
| Play / next / previous | Control the media player | Not set |
| Brightness up / down | Change brightness by 5%, never below about 1% | Not set |
| Print | Screenshot of all screens | Not set |
| Shift+Print | Screenshot of a selected area; Escape cancels | Not set |
| Alt+Print | Screenshot of the focused window | Not set |

Screenshots are saved to `Pictures/Screenshots` and copied to the clipboard. Volume, media and brightness keys and Super+Pause also work on the lock screen. The right Alt key is the Compose key.

### Sway defaults, unchanged

| Keys | Action |
|---|---|
| Super+Enter | Terminal (foot) |
| Super+Shift+Q | Close the window |
| Super+arrows, or Super+H/J/K/L | Move focus left/down/up/right |
| Super+Shift+arrows, or Super+Shift+H/J/K/L | Move the window |
| Super+1 … 0 | Go to workspace 1 … 10 |
| Super+Shift+1 … 0 | Move the window to workspace 1 … 10 |
| Super+B / Super+V | Open the next window beside / below |
| Super+E / Super+W / Super+S | Tiled / tabbed / stacked layout |
| Super+F | Fullscreen |
| Super+Shift+Space | Make the window floating, or tile it again |
| Super+left / right mouse button | Move / resize a floating window |
| Super+R | Resize mode: use the arrows, then Enter or Escape |
| Super+A | Focus the parent container |
| Super+Shift+Minus / Super+Minus | Hide a window in the scratchpad / show it |
| Super+Shift+C | Reload the Sway config |
| Super+Shift+E | Exit Sway, back to the text console |

In Waybar, click the volume, network or Bluetooth item to open its settings, right-click the volume to mute, and scroll on volume or brightness to change it. Click the moon to keep the laptop awake; see [Power management](#power-management).

## Configuration

The installer copies these into `~/.config`. The **In** column says where each one is in this repo: `common/` is [`common/config/`](../common/config), shared with the other system, and `debian/` is this directory. After editing a file in this repo, apply it with the command below, which needs no sudo, then reload Sway:

```sh
./debian/debian-install-sway.sh --configs-only
```

- A file in `~/.config` that differs from the repo is renamed to `<file>.bak-<date>` and replaced.
- `keyboard.conf`, `cursor.conf` and `scripts/idle.conf` hold your own choices, for example from `swaywzd`, so they are only copied when missing. To get the repo's version again, delete yours and run the command.
- Files that only you have stay, including those since deleted from the repo.
- To keep a change you made in `~/.config`, copy the file into the directory it came from. A change in `common/` applies to both systems.

| File | In | What it does |
|---|---|---|
| `.config/sway/config` | `common/` | Displays, touchpad, shortcuts, startup programs. Reload with Super+Shift+C; startup programs change at the next login |
| `.config/sway/system.conf` | `debian/` | What differs between the systems: wallpaper, laptop screen scale, file manager, SSH agent, and this system's own startup programs. Included by `config` |
| `.config/sway/keyboard.conf` | `common/` | Keyboard layouts, the shortcut that switches them, the Compose key and other XKB options. Edit it by hand and reload Sway, or use [swaywzd](../swaywzd/README.md) |
| `.config/sway/cursor.conf` | `debian/` | Mouse cursor theme and size. Edit it by hand and reload Sway, or use [swaywzd](../swaywzd/README.md), which also explains the separate setting of GTK apps |
| `.config/sway/scripts/screenshot.sh` | `common/` | The three screenshot modes |
| `.config/sway/scripts/volume.sh` | `common/` | Volume step (5%), and the popup and sound shown on a change |
| `.config/sway/scripts/brightness.sh` | `common/` | Brightness step (5%) and minimum (about 1%) |
| `.config/sway/scripts/auto-laptop-screen.sh` | `common/` | Turns the laptop screen off while an external monitor is in use, and back on when there is none |
| `.config/sway/scripts/idle-power.sh` | `common/` | What happens when you are idle or the screen is locked |
| `.config/sway/scripts/idle.conf` | `common/` | The times for the above. `swaywzd` edits it |
| `.config/sway/scripts/print-outputs.sh` | `common/` | Prints the current monitor layout as Sway config lines |
| `.config/foot/foot.ini` | `common/` | Terminal shell (fish) and font (Google Sans Code, size 14). Debian does not package this font, so foot uses Hack until you put the font files in `~/.local/share/fonts`. Also the colours: the standard VGA palette, so that `mc` looks right, with bold text in the bright colours. If fish shows commands in unreadable dark blue, run `set -U fish_color_command brblue` once. Applies to new windows. Ctrl+Plus / Ctrl+Minus only change the current window |
| `.config/waybar/config` | `common/` | Which items the bar shows and what clicks do |
| `.config/waybar/style.css` | `common/` | Bar colours and spacing |
| `.config/mako/config` | `common/` | How long notification popups stay on screen (7 seconds, volume 1.5 seconds). Apply with `makoctl reload` |
| `.config/swaylock/config` | `debian/` | How the lock screen looks. Applies the next time the screen locks |
| `.config/xdg-desktop-portal/sway-portals.conf` | `debian/` | Which program handles screen sharing, file dialogs and secrets for sandboxed apps; turns off the GTK `Inhibit` portal so apps such as Firefox keep the screen awake via Wayland |
| `etc/systemd/logind.conf.d/90-sway-power.conf` | `common/` | Power button and lid. Copied to `/etc`: run the installer again, without `--configs-only`, after editing |

### Monitors

Every screen uses 100% scale at first. If text on a laptop screen is too small, enable the `output eDP-1 scale 2` line in `.config/sway/system.conf`; values such as 1.5 work too.

The laptop screen turns off about a second after you connect an external monitor, and back on when you disconnect the last one; its windows move to the screen that is on. This is done by `auto-laptop-screen.sh`, which runs in the background. To use both screens at once, stop it with `pkill -f auto-laptop-screen.sh` and run `swaymsg output eDP-1 enable`; it starts again the next time you log in, not when you reload Sway. To always use both, remove its `exec` line from the Sway config. The script expects the laptop screen to be called `eDP-1`, which is usual; check with `swaymsg -t get_outputs`, and add another name after the script on its `exec` line.

The Dell U2724DE runs at 120 Hz (its own default is 60 Hz), set by its `output` line in the Sway config. Other monitors use their default mode.

External monitors are placed automatically. To arrange them yourself:

1. Open `wdisplays` from the app menu, arrange the monitors and click Apply. This lasts until you reload Sway or log out.
2. Before reloading, print the layout as config lines:

   ```sh
   ~/.config/sway/scripts/print-outputs.sh
   ```

3. Paste the lines into the "Displays" section of `common/config/.config/sway/config`, below the existing `output` lines, and reload with Super+Shift+C.

Monitors that are off, such as the laptop screen while an external monitor is in use, are not saved.

### Power management

| | On battery | On mains |
|---|---|---|
| Idle for 10 minutes | Screen off | Nothing |
| Idle for 15 minutes | Suspend | Screen off |
| Power button | Suspend | Suspend |
| Super+Pause | Suspend | Suspend |
| Close the lid | Suspend | Nothing |
| Close the lid with an external monitor connected | Nothing | Nothing |

- **Changing the times.** The idle rows above are the defaults. Change them on the Power tab of [swaywzd](../swaywzd/README.md), or edit `.config/sway/scripts/idle.conf` and log in again. Each time is in seconds or `off`: screen off and suspend separately for battery and mains, and the two lock screen times below.
- **Locking.** The screen locks before every suspend and with Super+Escape. By default it never locks just because you are idle; set `lock` for that. `locked_screen_off` turns the screen off sooner while it is locked.
- **Staying awake.** Click the moon in Waybar. It becomes a yellow cup with "awake", and the idle actions stop until you click it again. The power button and lid still work. Most video players and browsers do the same by themselves while a video plays and their window is visible; music alone may not. (`sway-portals.conf` turns off the GTK `Inhibit` portal so apps such as Firefox fall back to Sway's native Wayland idle-inhibit protocol instead of calling a portal that does not talk to Sway.)
- **Unplugging while idle.** If the laptop has been idle on mains for longer than the battery suspend time (15 minutes by default), it suspends within seconds of being unplugged.
- **Closing the lid on mains** leaves the laptop screen on until the 15 minutes are up. If you then unplug it, it keeps running until it has been idle for 15 minutes, so press the power button before putting it in a bag.
- **Changing the times.** Edit the `timeout` values (in seconds) at the end of the Sway config, then log out and back in.
- **On a text console**, without Sway, the power button and lid settings apply too, but nothing locks the screen first.
- **Computers without a battery** count as always on mains: they never suspend when idle.

### Network

A minimal Debian sets up its network in `/etc/network/interfaces`, and NetworkManager leaves the interfaces listed there alone. They keep working, but `nm-applet` cannot control them. The installer tells you if there are any and does not change them, because moving one interrupts the connection.

To move an interface to NetworkManager, do this at the computer itself, not over SSH. Have the Wi-Fi password ready. `enp1s0` is an example; use the name the installer printed.

```sh
sudo cp -a /etc/network/interfaces /root/interfaces.bak
sudo ifdown enp1s0
sudo nano /etc/network/interfaces    # put # before every line about enp1s0; keep the "lo" lines
sudo systemctl restart NetworkManager
nmcli device                         # should no longer say "unmanaged"
```

A wired connection then starts by itself. For Wi-Fi, choose the network in the tray icon, or run `nmtui`. If the interface is set up in a file in `/etc/network/interfaces.d/`, edit that file instead.

To go back, run `sudo cp -a /root/interfaces.bak /etc/network/interfaces`, then `sudo systemctl restart NetworkManager` and `sudo ifup enp1s0`.

### Changes outside the repo

- **`/etc/pam.d/login`** gets two lines that unlock gnome-keyring with your login password. Debian adds these only for graphical login managers. They are optional, so a problem with the keyring cannot block a login. The original is kept as `login.bak-<date>`. If a Debian update asks about this file, keep your version, or take the new one and run the installer again.
- **`/etc/systemd/logind.conf.d/90-sway-power.conf`** sets the power button and lid.
- **The `video` group** gets your user, for the brightness keys.
- **`~/.local/share/applications/`** gets a launcher for Chrome or Chromium, if installed; see the next section.

## Saved logins and credentials

| What | How it works in Sway |
|---|---|
| Claude Code and other tools that keep their login in a file in your home folder | Nothing needed |
| Firefox | Nothing needed; it has its own password store |
| Apps that use the "Secret Service" | They use gnome-keyring, which your login password unlocks |
| Google Chrome and Chromium | Their launchers get `--password-store=gnome-libsecret`. Without it, they do not find gnome-keyring in Sway |
| SSH keys | The terminal, the app menu and everything started from them use `gcr-ssh-agent`. It asks for a key's passphrase in a window and can remember it in the keyring |

- **Start Chrome or Chromium from the app menu.** Typing its name in a terminal skips the launcher; there, add `--password-store=gnome-libsecret` yourself.
- **The launcher is a copy** of the one from the package. Run the installer again to refresh it, or after installing one of these browsers.
- **Automatic unlocking needs you to type your password at login**, and the keyring password must be the same as your login password. With automatic login, the keyring asks for its password instead. Changing your password with `passwd` changes both.

## Choices explained

- **No login manager.** The text console is enough for one user. If you want a login screen later, `greetd` with `tuigreet` is a small one; its file in `/etc/pam.d/` then needs the two keyring lines too.
- **gnome-keyring, not KeePassXC.** It unlocks by itself at login. KeePassXC must be unlocked by hand in each session.
- **Thunar.** Light, actively maintained, and it does not need the rest of Xfce.
- **lxpolkit.** It does one thing and needs few other packages.
- **NetworkManager**, although Debian's own setup would do for a wired computer: it makes changing Wi-Fi networks and using VPNs easy.
- **Waybar, not swaybar.** Swaybar comes with Sway but only prints text, and its tray is limited. Waybar has ready-made volume, network, Bluetooth and battery items, click actions, and a tray where applet menus work.
- **Bluetooth and network appear twice in the bar.** The Waybar items show status at a glance; the tray icons have the full menus. To drop the first, remove `network` or `bluetooth` from `modules-right`.
- **Only needed packages.** The installer skips the packages Debian merely recommends, and lists the useful ones itself.

## Troubleshooting

- **Sway does not start:** run `sway -d 2> ~/sway.log` and read the end of the file. In a virtual machine, turn on 3D acceleration, or try `WLR_RENDERER=pixman sway`. With the NVIDIA driver, Sway needs `sway --unsupported-gpu`.
- **Wi-Fi or graphics hardware missing:** it may need firmware. Run `sudo dmesg | grep -i firmware`, and see the `firmware-*` packages in Debian's `non-free-firmware` section.
- **Brightness keys do nothing:** run `brightnessctl -c backlight set 5%+` in a terminal. If it says "Permission denied", check that `groups` lists `video`; if not, log out and back in.
- **The network icon says the device is not managed:** see [Network](#network).
- **An app asks you to log in again:** check that the keyring is running with `busctl --user status org.freedesktop.secrets`. If a window asks for the keyring password after each login, it differs from your login password.
- **SSH does not ask for the key passphrase:** `echo $SSH_AUTH_SOCK` in foot should end in `/gcr/ssh`.
- **Config error after editing:** run `sway --validate`.

## Undo

```sh
# First copy elsewhere any backup you want to keep; the installer made these
find ~/.config -name '*.bak-*'

# Remove the configs. This also deletes your own files and backups inside these folders
rm -r ~/.config/sway ~/.config/foot ~/.config/waybar ~/.config/mako ~/.config/swaylock ~/.config/xdg-desktop-portal/sway-portals.conf

# The keyring lines at login: delete the comment and the two pam_gnome_keyring.so lines
sudoedit /etc/pam.d/login

# The power button and lid settings
sudo rm /etc/systemd/logind.conf.d/90-sway-power.conf
sudo systemctl reload systemd-logind.service

# The browser launchers
rm -f ~/.local/share/applications/google-chrome.desktop ~/.local/share/applications/chromium.desktop

# Uninstall the desktop
sudo apt remove sway swaybg sway-backgrounds swayidle swaylock xwayland foot fish waybar \
    fuzzel mako-notifier libnotify-bin grim slurp wl-clipboard brightnessctl brightness-udev \
    playerctl pavucontrol blueman network-manager-gnome thunar tumbler wdisplays lxpolkit \
    xdg-desktop-portal-wlr xdg-desktop-portal-gtk gnome-keyring libpam-gnome-keyring
```

Before running `sudo apt autoremove`, check that its list does not contain anything you use. `network-manager` is left installed, because it may be your only connection by now. If you added the automatic start, delete those lines from `~/.profile` too.
