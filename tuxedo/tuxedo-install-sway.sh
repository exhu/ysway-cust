#!/usr/bin/env bash
# Installs Sway and its companion tools on TUXEDO OS 24.04 and copies the
# configs from this directory and common/config into ~/.config. Safe to run more
# than once. With --configs-only it only copies the configs, without apt or sudo.
# See tuxedo.md for what each package does.
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_CONFIG="$REPO_DIR/.config"
# Shared by all systems; a file in REPO_CONFIG wins over the same one here
COMMON_CONFIG="$REPO_DIR/../common/config"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
STAMP="$(date +%Y%m%d-%H%M%S)"

PACKAGES=(
    # Core session: compositor, wallpaper, idle timer, lock, X11 apps, terminal and its shell, bar, icons
    sway swaybg swayidle swaylock xwayland foot fish waybar fonts-font-awesome
    # Wallpaper for the background and lock screen (already part of TUXEDO OS)
    plasma-workspace-wallpapers
    # App menu and notifications
    fuzzel mako-notifier libnotify-bin
    # Screenshots and clipboard
    grim slurp wl-clipboard jq
    # Brightness (brightness-udev: permission to change it without root), media keys, sound,
    # and the sound played on volume change (paplay, Plasma's sound theme)
    brightnessctl brightness-udev playerctl pavucontrol wireplumber
    pulseaudio-utils ocean-sound-theme
    # Tray applets
    blueman network-manager-gnome
    # File manager (already part of TUXEDO OS)
    dolphin
    # Visual monitor layout
    wdisplays
    # Screen sharing, file dialogs, admin password prompts
    xdg-desktop-portal-wlr xdg-desktop-portal-gtk polkit-kde-agent-1
    # Saved logins: unlocks KWallet at login (both already part of TUXEDO OS)
    libpam-kwallet5 socat
)

info() { printf '==> %s\n' "$*"; }
die() { printf 'Error: %s\n' "$*" >&2; exit 1; }

# install_file <path relative to .config>
# Copies one file, backing up a different one that is in the way. The files that
# swaywzd saves hold your own choices, so they are only copied when missing.
install_file() {
    local source="$REPO_CONFIG/$1" target="$CONFIG_HOME/$1"
    [[ -f "$source" ]] || source="$COMMON_CONFIG/.config/$1"

    if [[ -L "$target" && "$(readlink -f -- "$target")" == "$(readlink -f -- "$source")" ]]; then
        rm -- "$target"
        info "Removed the link: $target"
    elif [[ -f "$target" && ! -L "$target" ]] && cmp -s -- "$source" "$target" &&
        [[ "$(stat -c %a -- "$source")" == "$(stat -c %a -- "$target")" ]]; then
        return
    elif [[ -f "$target" ]]; then
        case "$1" in
            sway/keyboard.conf | sway/cursor.conf | sway/scripts/idle.conf)
                info "Kept your own: $target"
                return
                ;;
        esac
    fi
    if [[ -e "$target" || -L "$target" ]]; then
        mv -- "$target" "$target.bak-$STAMP"
        info "Backed up: $target.bak-$STAMP"
    fi
    mkdir -p -- "$(dirname -- "$target")"
    # Finish a copy first, so that a running program never reads half a file
    cp --preserve=mode -- "$source" "$target.new-$STAMP"
    mv -T -- "$target.new-$STAMP" "$target"
    info "Copied: $target"
}

# copy_config <path relative to .config>
# Copies a file or a whole directory, from common/config and from this
# directory. Files that only you have stay.
copy_config() {
    local source="$REPO_CONFIG/$1" target="$CONFIG_HOME/$1" root file

    # Earlier versions of this script linked the configs into the repo. Some of
    # the linked directories are gone from it since.
    if [[ -L "$target" && ! -f "$source" && ! -f "$COMMON_CONFIG/.config/$1" ]]; then
        if [[ "$(readlink -m -- "$target")" == "$(readlink -m -- "$source")" ]]; then
            rm -- "$target"
            info "Removed the link: $target"
        else
            mv -- "$target" "$target.bak-$STAMP"
            info "Backed up: $target.bak-$STAMP"
        fi
    fi
    while IFS= read -r -d '' file; do
        install_file "$file"
    done < <(for root in "$COMMON_CONFIG/.config" "$REPO_CONFIG"; do
        [[ ! -e "$root/$1" ]] || (cd -- "$root" && find "$1" -type f -print0)
    done | sort -zu)
}

# These packages add themselves to every graphical session, Plasma included.
# Sway starts what it needs from its own config, so switch that off.
keep_plasma_clean() {
    systemctl --user mask waybar.service mako.service foot-server.service foot-server.socket

    local autostart="$CONFIG_HOME/autostart/blueman.desktop"
    if [[ ! -e "$autostart" ]]; then
        mkdir -p -- "$(dirname -- "$autostart")"
        printf '[Desktop Entry]\nType=Application\nName=Blueman Applet\nHidden=true\n' > "$autostart"
        info "Disabled Blueman autostart: $autostart"
    fi

    # mako also registers for on-demand start. Prefer Plasma's own entry, so
    # that an early notification in Plasma cannot start mako instead.
    local plasma_entry override="$DATA_HOME/dbus-1/services/org.freedesktop.Notifications.service"
    plasma_entry="$(grep -ls '^Exec=.*plasma_waitforname org.freedesktop.Notifications' /usr/share/dbus-1/services/*.service | head -n 1 || true)"
    if [[ -n "$plasma_entry" && ! -e "$override" && ! -L "$override" ]]; then
        mkdir -p -- "$(dirname -- "$override")"
        ln -s -- "$plasma_entry" "$override"
        info "Kept Plasma as the default notification service: $override"
    fi
}

# KDE apps such as Dolphin start Plasma's background service, kded6, on demand.
# In Sway it takes over the tray's D-Bus name without providing a tray: icons
# vanish when Waybar restarts, and blueman-tray restarts itself in an endless
# loop. Refuse to start it in Sway; Plasma starts it as before.
keep_kded_out_of_sway() {
    local override="$DATA_HOME/dbus-1/services/org.kde.kded6.service"
    local marker="# Generated by tuxedo-install-sway.sh"

    if [[ -e "$override" || -L "$override" ]] && ! grep -qsxF "$marker" "$override"; then
        info "Left your own kded6 service file alone: $override"
        return 0
    fi
    mkdir -p -- "$(dirname -- "$override")"
    cat > "$override" <<EOF
$marker
[D-BUS Service]
Name=org.kde.kded6
Exec=/bin/sh -c '[ "\$XDG_CURRENT_DESKTOP" = sway ] && exit 1; exec /usr/bin/kded6'
EOF
    info "kded6 does not start in Sway: $override"
}

# KDE apps share one app database with Plasma. They build it from the menu file
# $XDG_MENU_PREFIX selects, and only Plasma's prefixed file exists. A KDE app
# started without the prefix would save an empty database, leaving Plasma
# without apps and icons. Provide the unprefixed name too.
keep_kde_app_list() {
    local source=/etc/xdg/menus/plasma-applications.menu
    local target="$CONFIG_HOME/menus/applications.menu"

    [[ -f "$source" ]] || return 0
    if [[ ! -e "$target" && ! -L "$target" ]]; then
        mkdir -p -- "$(dirname -- "$target")"
        ln -s -- "$source" "$target"
        info "Linked: $target -> $source"
    fi
    # Repair a database that is already empty
    if command -v kbuildsycoca6 > /dev/null; then
        XDG_MENU_PREFIX=plasma- QT_QPA_PLATFORM=offscreen kbuildsycoca6 --noincremental ||
            info "Could not rebuild the KDE app list; see Troubleshooting in tuxedo.md"
    fi
}

# Chrome picks its password store by desktop name and does not know that Sway
# has KWallet, so it could not read the logins saved in Plasma. Tell it.
# The launcher is a patched copy of the packaged one, refreshed on each run.
chrome_use_kwallet() {
    local packaged=/usr/share/applications/google-chrome.desktop
    local launcher="$DATA_HOME/applications/google-chrome.desktop"
    local marker="# Generated by tuxedo-install-sway.sh"

    [[ -f "$packaged" ]] || return 0
    if [[ -e "$launcher" || -L "$launcher" ]] && ! grep -qsxF "$marker" "$launcher"; then
        info "Left your own Chrome launcher alone: $launcher"
        info "  For saved logins in Sway, add --password-store=kwallet6 to its Exec lines"
        return 0
    fi
    mkdir -p -- "$(dirname -- "$launcher")"
    {
        printf '%s\n' "$marker"
        sed -E 's|^(Exec=[^ ]*google-chrome-stable)|\1 --password-store=kwallet6|' "$packaged"
    } > "$launcher"
    info "Chrome uses KWallet: $launcher"
}

# Power button and lid. Plasma blocks systemd-logind from handling these and uses
# its own settings, so this only matters in Sway and on the login screen.
set_power_button_and_lid() {
    local file=etc/systemd/logind.conf.d/90-sway-power.conf

    if cmp -s -- "$COMMON_CONFIG/$file" "/$file"; then
        info "Already installed: /$file"
    else
        if [[ -e "/$file" ]]; then
            sudo mv -- "/$file" "/$file.bak-$STAMP"
            info "Backed up: /$file.bak-$STAMP"
        fi
        sudo install -D -m 644 -- "$COMMON_CONFIG/$file" "/$file"
        info "Installed: /$file"
    fi
    # Reload, not restart: a restart could disturb the running session
    sudo systemctl reload systemd-logind.service
}

CONFIGS_ONLY=false
case "$#:${1:-}" in
    0:) ;;
    1:--configs-only) CONFIGS_ONLY=true ;;
    *) die "usage: $0 [--configs-only]" ;;
esac

[[ $EUID -ne 0 ]] || die "run this as your normal user; it calls sudo when needed."

# shellcheck source=/dev/null
. /etc/os-release
[[ "${ID:-}" == tuxedo && "${VERSION_ID:-}" == 24.04 ]] ||
    die "this script is for TUXEDO OS 24.04, found ${PRETTY_NAME:-unknown} ${VERSION_ID:-}."

if ! $CONFIGS_ONLY; then
    info "Installing packages"
    sudo apt-get update
    sudo apt-get install --no-install-recommends "${PACKAGES[@]}"
fi

info "Copying configs"
copy_config sway
copy_config foot
copy_config waybar
copy_config mako
copy_config swaylock
copy_config xdg-desktop-portal/sway-portals.conf

if $CONFIGS_ONLY; then
    info "Checking the Sway config"
    WLR_BACKENDS=headless sway --validate --config "$CONFIG_HOME/sway/config"
    info "Done. In Sway, reload with Super+Shift+C."
    exit 0
fi

info "Keeping the Plasma session unchanged"
keep_plasma_clean

info "Keeping Plasma's background service out of Sway"
keep_kded_out_of_sway

info "Keeping the KDE app list complete"
keep_kde_app_list

info "Setting up saved logins"
chrome_use_kwallet

info "Setting the power button and lid"
set_power_button_and_lid

info "Checking the Sway config"
WLR_BACKENDS=headless sway --validate --config "$CONFIG_HOME/sway/config"

info "Done. Log out and choose \"Sway\" in the session menu of the login screen."
