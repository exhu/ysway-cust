# Sway on the TUXEDO laptop

A guide to what `tuxedo-install-sway.sh` installs, how it is configured, and why.

Sway is a tiling window manager for Wayland: it arranges windows side by side and is driven mostly from the keyboard. Unlike Plasma, it is only a window manager. The bar, app menu, notifications, lock screen and so on are separate small programs, which is why the package list is long. Plasma stays installed, and you choose between them on the login screen.

## Install

```sh
./tuxedo/tuxedo-install-sway.sh
```

Run it as your normal user; it asks for your sudo password to install packages and the power button and lid settings. Then log out and choose **Sway** in the session menu of the login screen. It is safe to run again.

## Packages

"Defaults" means there is no config file for it in this repo.

| Package | What it is and why it is here | Configured in |
|---|---|---|
| **Core** | | |
| `sway` | The window manager itself | `.config/sway/config` |
| `swaybg` | Draws the desktop background (the DarkestHour wallpaper here, also used by the lock screen) | `$wallpaper` in `.config/sway/system.conf` |
| `plasma-workspace-wallpapers` | Contains the DarkestHour wallpaper. Already part of TUXEDO OS | `$wallpaper` in `.config/sway/system.conf`, and `.config/swaylock/config` |
| `swayidle` | Runs commands when you are inactive: screens off, lock and suspend | `.config/sway/scripts/idle-power.sh` |
| `swaylock` | The lock screen; type your login password and press Enter. It shows a ring with the keyboard layout, Caps Lock state and failed attempts | `.config/swaylock/config` |
| `xwayland` | Lets older X11 apps run in Sway | Defaults |
| `foot` | Terminal: small, fast, made for Wayland | `.config/foot/foot.ini` |
| `fish` | The shell that foot starts. The login shell is not changed | foot config, `shell` |
| `waybar` | The bar at the top: workspaces, status, tray | `.config/waybar/` |
| `fonts-font-awesome` | The icons shown in Waybar | n/a |
| **Menu and notifications** | | |
| `fuzzel` | The app menu. Super+D opens a search box; type part of an app name and press Enter | sway config, `$menu` |
| `mako-notifier` | mako shows notification popups. Plasma has this built in, Sway does not. Popups disappear after 7 seconds, critical ones stay. Click a popup to dismiss it | `.config/mako/config` |
| `libnotify-bin` | The `notify-send` command, used by the screenshot script | n/a |
| **Screenshots and clipboard** | | |
| `grim` | Takes the screenshot | `.config/sway/scripts/screenshot.sh` |
| `slurp` | Lets you select an area with the mouse | same script |
| `wl-clipboard` | Copies the image to the clipboard (`wl-copy`, `wl-paste`) | same script |
| `jq` | Reads Sway's window list to find the focused window | same script |
| **Brightness and sound** | | |
| `brightnessctl` | Changes screen brightness | `.config/sway/scripts/brightness.sh` |
| `brightness-udev` | Lets users in the `video` group change brightness without root. Without it, the brightness keys do nothing | n/a |
| `playerctl` | Play, pause, next and previous for media players and browsers | sway config, key bindings |
| `wireplumber` | Provides `wpctl`, which changes volume. Already used by Plasma | `.config/sway/scripts/volume.sh` |
| `pulseaudio-utils` | Provides `paplay`, which plays the sound when the volume changes | same script |
| `ocean-sound-theme` | The sound itself, the same one as in Plasma. Already part of TUXEDO OS | same script |
| `pavucontrol` | Sound settings window: choose outputs, volume per app | Defaults |
| **Applets** | | |
| `blueman` | Bluetooth tray icon and device manager for pairing | Defaults |
| `network-manager-gnome` | `nm-applet`, the Wi-Fi and VPN tray icon, plus a connection editor. It uses the same connections as Plasma | Defaults |
| **Files** | | |
| `dolphin` | File manager, the same one as in Plasma. Already part of TUXEDO OS | sway config, `$files` and `$kde_env` |
| **Monitors** | | |
| `wdisplays` | Visual tool to arrange monitors. Changes are temporary; see [Monitors](#monitors) | n/a |
| **Desktop integration** | | |
| `xdg-desktop-portal-wlr` | Screen sharing, for example in browser calls | `.config/xdg-desktop-portal/sway-portals.conf` |
| `xdg-desktop-portal-gtk` | File dialogs for sandboxed apps such as Flatpaks | same file |
| `polkit-kde-agent-1` | Shows the password window when an app needs admin rights | Defaults |
| **Saved logins** | | |
| `libpam-kwallet5` | Unlocks KWallet, KDE's password store, with your login password. Already part of TUXEDO OS | sway config, startup programs |
| `socat` | Used by the unlock step above. Already installed | n/a |

## Shortcuts

Super is the key with the logo. Shortcuts are tied to physical keys, so they also work while the Russian layout is active.

### Added or changed here

| Keys | Action | In default Sway |
|---|---|---|
| Super+D | App menu (fuzzel) | Same key, but opens `wmenu` |
| Super+Shift+F | File manager (Dolphin) | Not used |
| Super+Escape | Lock the screen | No lock shortcut. Super+L is taken by "focus right" |
| Super+Pause | Suspend (sleep), on battery and on mains; locks the screen first | Not used |
| Super+Space | Switch keyboard layout, as in Plasma | Switches focus between tiled and floating windows |
| Super+Tab | Switch focus between tiled and floating windows | Not used |
| Volume up / down / mute | Change volume by 5%, up to 100%; mute. Shows the level and plays a sound at that level | Not set |
| Microphone mute | Mute the microphone | Not set |
| Play / next / previous | Control the media player | Not set |
| Brightness up / down | Change brightness by 5%, never below about 1% | Not set |
| Print | Screenshot of all screens | Not set |
| Shift+Print | Screenshot of a selected area; Escape cancels | Not set |
| Alt+Print | Screenshot of the focused window | Not set |

Screenshots are saved to `Pictures/Screenshots` and copied to the clipboard. Volume, media and brightness keys and Super+Pause also work on the lock screen. The right Alt key is the Compose key, as in Plasma.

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
| Super+Shift+E | Log out |

In Waybar, click the volume, network or Bluetooth item to open its settings, right-click the volume to mute, and scroll on volume or brightness to change it. Click the moon to keep the laptop awake; see [Power management](#power-management).

## Configuration

The installer copies these into `~/.config`. The **In** column says where each one is in this repo: `common/` is [`common/config/`](../common/config), shared with the other system, and `tuxedo/` is this directory. After editing a file in this repo, apply it with the command below, which needs no sudo, then reload Sway:

```sh
./tuxedo/tuxedo-install-sway.sh --configs-only
```

- A file in `~/.config` that differs from the repo is renamed to `<file>.bak-<date>` and replaced.
- `keyboard.conf`, `cursor.conf` and `scripts/idle.conf` hold your own choices, for example from `swaywzd`, so they are only copied when missing. To get the repo's version again, delete yours and run the command.
- Files that only you have stay, including those since deleted from the repo.
- To keep a change you made in `~/.config`, copy the file into the directory it came from. A change in `common/` applies to both systems.

| File | In | What it does |
|---|---|---|
| `.config/sway/config` | `common/` | Displays, touchpad, shortcuts, startup programs. Reload with Super+Shift+C; startup programs change at the next login |
| `.config/sway/system.conf` | `tuxedo/` | What differs between the systems: wallpaper, laptop screen scale, file manager, SSH agent, and this system's own startup programs. Included by `config` |
| `.config/sway/keyboard.conf` | `common/` | Keyboard layouts, the shortcut that switches them, the Compose key and other XKB options. Edit it by hand and reload Sway, or use [swaywzd](../swaywzd/README.md) |
| `.config/sway/cursor.conf` | `tuxedo/` | Mouse cursor theme and size. Edit it by hand and reload Sway, or use [swaywzd](../swaywzd/README.md), which also explains the separate setting of GTK apps |
| `.config/sway/scripts/screenshot.sh` | `common/` | The three screenshot modes |
| `.config/sway/scripts/volume.sh` | `common/` | Volume step (5%), and the popup and sound shown on a change |
| `.config/sway/scripts/brightness.sh` | `common/` | Brightness step (5%) and minimum (about 1%) |
| `.config/sway/scripts/auto-laptop-screen.sh` | `common/` | Turns the laptop screen off while an external monitor is in use, and back on when there is none |
| `.config/sway/scripts/idle-power.sh` | `common/` | What happens when you are idle or the screen is locked |
| `.config/sway/scripts/idle.conf` | `common/` | The times for the above. `swaywzd` edits it |
| `.config/sway/scripts/print-outputs.sh` | `common/` | Prints the current monitor layout as Sway config lines |
| `.config/foot/foot.ini` | `common/` | Terminal shell (fish) and font (Google Sans Code, size 14). The installer does not install this font: on a new system, put its files in `~/.local/share/fonts`. Without it, foot uses Hack or the system monospace font. Also the colours: the standard VGA palette, so that `mc` looks right, with bold text in the bright colours. If fish shows commands in unreadable dark blue, run `set -U fish_color_command brblue` once. Applies to new windows. Ctrl+Plus / Ctrl+Minus only change the current window |
| `.config/waybar/config` | `common/` | Which items the bar shows and what clicks do |
| `.config/waybar/style.css` | `common/` | Bar colours and spacing |
| `.config/mako/config` | `common/` | How long notification popups stay on screen (7 seconds, volume 1.5 seconds). Apply with `makoctl reload` |
| `.config/swaylock/config` | `tuxedo/` | How the lock screen looks. Applies the next time the screen locks |
| `.config/xdg-desktop-portal/sway-portals.conf` | `tuxedo/` | Which program handles screen sharing, file dialogs and secrets for sandboxed apps; turns off the GTK `Inhibit` portal so apps such as Firefox keep the screen awake via Wayland |
| `etc/systemd/logind.conf.d/90-sway-power.conf` | `common/` | Power button and lid. Copied to `/etc`: run the installer again, without `--configs-only`, after editing |

### Monitors

The laptop screen uses 200% scale, as in Plasma. It turns off about a second after you connect an external monitor (the delay avoids distorted windows after a suspend, a Sway 1.9 bug) and back on when you disconnect the last one; its windows move to the screen that is on. This is done by `auto-laptop-screen.sh`, which runs in the background. To use both screens at once, stop it with `pkill -f auto-laptop-screen.sh` and run `swaymsg output eDP-1 enable`; it starts again the next time you log in, not when you reload Sway. To always use both, remove its `exec` line from the Sway config.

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
- **Plasma** keeps its own power settings. The power button and lid settings also apply on the login screen.

### Changes outside the repo, to keep Plasma as it was

Some packages start themselves in every desktop session. The installer turns that off for your user, and Sway starts what it needs itself:

- **`waybar`, `mako` and `foot-server` user services are masked** (blocked from starting). Otherwise Plasma could get a second bar, and mako could replace Plasma's notifications.
- **`~/.config/autostart/blueman.desktop`** hides Blueman in Plasma, which has its own Bluetooth applet.
- **`~/.local/share/dbus-1/services/org.freedesktop.Notifications.service`** links to Plasma's own file, so that a notification sent early in login does not start mako in Plasma.

One more file works the other way round and keeps a Plasma part out of Sway: **`~/.local/share/dbus-1/services/org.kde.kded6.service`**. Dolphin and other KDE apps start `kded6`, Plasma's background service, on demand. In Sway it takes over the tray's D-Bus name without providing a tray, so after Waybar restarts, tray icons disappear and `blueman-tray` uses a full CPU core. The file refuses to start `kded6` in Sway and starts it normally elsewhere.

**`~/.config/menus/applications.menu`** links to Plasma's own menu file. KDE apps in Sway and Plasma share one app database, and a KDE app started without `XDG_MENU_PREFIX` looks for this file name. Without the link it saves an empty database, and Plasma then shows an empty app menu and generic taskbar icons.

The installer also creates `~/.local/share/applications/google-chrome.desktop`, explained in the next section.

## Saved logins and credentials

Sway uses the same password store as Plasma, KWallet, so logins saved in one work in the other.

| What | How it works in Sway |
|---|---|
| Claude Code and other tools that keep their login in a file in your home folder | Nothing needed |
| Firefox | Nothing needed; it has its own password store |
| Apps that use KWallet or the "Secret Service" | The login screen passes your password to KWallet, and Sway runs `pam_kwallet_init` at startup to finish unlocking it |
| Google Chrome | Its launcher gets `--password-store=kwallet6`. Without it, Chrome does not use KWallet in Sway and cannot read the logins it saved in Plasma |
| SSH keys | The terminal and the app menu, and everything started from them, use the same SSH agent as Plasma (`gpg-agent`) |

- **Start Chrome from the app menu.** Typing `google-chrome` in a terminal skips the launcher; there, add `--password-store=kwallet6` yourself.
- **The launcher is a copy** of the one from the Chrome package, and Plasma uses it too. Run the installer again to refresh it.
- **Automatic unlocking needs you to type your password at login**, and the wallet password must be the same as your login password. With automatic login or a fingerprint, KWallet asks for its password instead.

## Choices explained

- **Waybar, not swaybar.** Swaybar comes with Sway but only prints text, and its tray is limited. Waybar has ready-made volume, network, Bluetooth and battery items, click actions, and a tray where applet menus work.
- **Bluetooth and network appear twice in the bar.** The Waybar items show status at a glance; the tray icons have the full menus, for example to choose a Wi-Fi network. To drop the first, remove `network` or `bluetooth` from `modules-right`.
- **The tray has a light background.** The `tuxedo-breeze-dark` icon theme takes its tray icons from the light `breeze` theme. Plasma recolours them, Waybar does not, so the network and Telegram icons would be near-black on a dark bar.
- **Waybar's `pulseaudio` module, not `wireplumber`.** Ubuntu's Waybar is built for WirePlumber 0.4 and this system runs 0.5. The `pulseaudio` module works through PipeWire regardless.
- **Dolphin as the file manager.** It is already installed and works with KWallet. Outside Plasma, KDE apps need two variables, which the Sway config sets for Sway only: `XDG_MENU_PREFIX=plasma-`, so that "Open With" lists your apps, and `QT_QPA_PLATFORMTHEME=kde`, so that they use the Plasma theme and icons.
- **Power.** See [Power management](#power-management). By default, being idle never locks the screen by itself.

## Troubleshooting

- **Laptop screen very dark:** press the brightness up key. Brightness carries over from Plasma.
- **Brightness keys do nothing:** run `brightnessctl -c backlight set 5%+` in a terminal. If it says "Permission denied", check that `brightness-udev` is installed and that `groups` lists `video`.
- **Wi-Fi asks for a password once:** Plasma may have stored it in KWallet in a form that `nm-applet` does not find. Enter it again.
- **An app asks you to log in again:** check that the wallet is running with `busctl --user status org.freedesktop.secrets`. If it is not, log out and back in, typing your password.
- **Config error after editing:** run `sway --validate`.
- **Tray icons missing, or `blueman-tray` uses a lot of CPU:** check `pgrep -x kded6`. If it is running in Sway, run `pkill -x kded6`, then log out and back in. Run the installer again if it comes back.
- **Plasma's app menu is empty and taskbar icons are generic:** run `XDG_MENU_PREFIX=plasma- kbuildsycoca6 --noincremental`, then `systemctl --user restart plasma-plasmashell`. Run the installer again if it comes back.
- **"Open With" in Dolphin is empty:** run `XDG_MENU_PREFIX=plasma- kbuildsycoca6 --noincremental` to rebuild the app list, then restart Dolphin.

## Undo

```sh
# First copy elsewhere any backup you want to keep; the installer made these
find ~/.config -name '*.bak-*'

# Remove the configs. This also deletes your own files and backups inside these folders
rm -r ~/.config/sway ~/.config/foot ~/.config/waybar ~/.config/mako ~/.config/swaylock ~/.config/xdg-desktop-portal/sway-portals.conf

# Uninstall what only Sway needs
sudo apt remove sway swaybg swayidle swaylock foot waybar fuzzel mako-notifier \
    grim slurp wl-clipboard brightnessctl brightness-udev playerctl pavucontrol blueman \
    network-manager-gnome xdg-desktop-portal-wlr libnotify-bin wdisplays

# Then undo the Plasma adjustments
systemctl --user unmask waybar.service mako.service foot-server.service foot-server.socket
rm ~/.config/autostart/blueman.desktop
rm ~/.local/share/dbus-1/services/org.freedesktop.Notifications.service
rm ~/.local/share/dbus-1/services/org.kde.kded6.service
rm ~/.config/menus/applications.menu

# The power button and lid settings
sudo rm /etc/systemd/logind.conf.d/90-sway-power.conf
sudo systemctl reload systemd-logind.service

# And the Chrome launcher
rm ~/.local/share/applications/google-chrome.desktop
```

`xwayland`, `fish`, `jq`, `wireplumber`, `fonts-font-awesome`, `xdg-desktop-portal-gtk`, `polkit-kde-agent-1`, `dolphin`, `libpam-kwallet5` and `socat` were there before Sway, and Plasma uses some of them, so leave them installed.
