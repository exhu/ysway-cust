My personal swaywm customization (configs, scripts, tools).

## TUXEDO OS 24.04 laptop

```sh
./tuxedo/tuxedo-install-sway.sh
```

Then log out and choose **Sway** on the login screen. Packages, shortcuts, configuration and how to undo it: [tuxedo/tuxedo.md](tuxedo/tuxedo.md).

## Common scripts

These work on any system with Sway and Python 3. To list the shortcuts of the running Sway session:

```sh
./common/scripts/list-shortcuts.py
```

It shows the config Sway has loaded, so reload Sway to see your latest edits.

## Setting up another system

Give each OS or computer its own directory, using `tuxedo/` as the example. The TUXEDO setup borrows several things from KDE Plasma. On a system without KDE, choose a replacement for each:

| Needed for | On TUXEDO (KDE) | Without KDE |
|---|---|---|
| Saved logins (Secret Service) | KWallet | `gnome-keyring`, or KeePassXC with its Secret Service option turned on |
| Unlocking them at login | `libpam-kwallet5`, plus `pam_kwallet_init` in the Sway config | The gnome-keyring PAM module (`libpam-gnome-keyring` on Debian and Ubuntu), in the PAM file of your login manager. KeePassXC is unlocked by hand |
| Secrets for sandboxed apps, in `sway-portals.conf` | `org.freedesktop.impl.portal.Secret=kwallet` | `=gnome-keyring` |
| Chrome and Chromium | `--password-store=kwallet6` | `--password-store=gnome-libsecret` |
| SSH agent, `$with_agent` in the Sway config | `gpg-agent` socket | Any one agent: `gpg-agent`, `ssh-agent`, or `gcr-ssh-agent` from GNOME. Set `SSH_AUTH_SOCK` to its socket |
| Admin password prompts | `polkit-kde-agent-1` | `mate-polkit` or `lxpolkit`, started from the Sway config |
| Login screen | SDDM | Any that offers Wayland sessions, such as `greetd` or GDM, or run `sway` from a text console |

Notes:

- **PAM module, for gnome-keyring:** the login manager's file in `/etc/pam.d/` needs `auth optional pam_gnome_keyring.so` and `session optional pam_gnome_keyring.so auto_start`. Some distributions add these for you. Keep a root shell open while editing PAM files, because a mistake can lock you out.
- **Run only one Secret Service.** If KWallet and gnome-keyring are both installed, turn one off.
- **Type your password at login.** Automatic or fingerprint login leaves the keyring locked.
- **Without any keyring**, some apps ask you to log in every time, and others save logins with little or no encryption. Tools that keep logins in files, such as Claude Code, are not affected.
- **Do not copy a Chrome profile between systems** and expect to stay logged in: its key is in the old system's keyring.
- **Check it works:** `busctl --user status org.freedesktop.secrets` should show a running process.
- **Also check** package names, the path of the polkit agent, the backlight device name in the Waybar config, and the display names and scale in the Sway config. All of these differ between systems.
