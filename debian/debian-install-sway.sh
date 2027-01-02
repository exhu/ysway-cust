#!/usr/bin/env bash
# Installs Sway and its companion tools on a minimal Debian 13 without a desktop
# or login manager, and copies the configs from this directory and
# common/config into ~/.config.
# Safe to run more than once. With --configs-only it only copies the configs,
# without apt or sudo. See debian.md for what each package does.
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_CONFIG="$REPO_DIR/.config"
# Shared by all systems; a file in REPO_CONFIG wins over the same one here
COMMON_CONFIG="$REPO_DIR/../common/config"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
STAMP="$(date +%Y%m%d-%H%M%S)"

PACKAGES=(
    # Core session: compositor, wallpaper, idle timer, lock, X11 apps, terminal and its shell, bar
    sway swaybg sway-backgrounds swayidle swaylock xwayland foot fish waybar
    # Login session, D-Bus and admin rights
    libpam-systemd dbus-user-session polkitd lxpolkit
    # Fonts and icons
    fonts-noto-core fonts-hack fonts-font-awesome adwaita-icon-theme librsvg2-common
    # App menu and notifications
    fuzzel mako-notifier libnotify-bin
    # Screenshots and clipboard
    grim slurp wl-clipboard jq xdg-user-dirs
    # Brightness (brightness-udev: permission to change it without root) and media keys
    brightnessctl brightness-udev playerctl
    # Sound, and the sound played on volume change (paplay, sound theme)
    pipewire-audio rtkit pavucontrol pulseaudio-utils sound-theme-freedesktop
    # Network and Bluetooth, with tray applets
    network-manager wpasupplicant wireless-regdb network-manager-gnome blueman
    # File manager: USB drives and trash, thumbnails, saved settings
    thunar gvfs gvfs-backends udisks2 tumbler xfconf
    # Visual monitor layout
    wdisplays
    # Screen sharing, file dialogs, opening links
    xdg-desktop-portal-wlr xdg-desktop-portal-gtk xdg-utils
    # Saved logins, unlocked at login; also brings the SSH agent
    gnome-keyring libpam-gnome-keyring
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

# Lets the login password unlock gnome-keyring. Debian does this for graphical
# login managers only, not for the text console. The module is optional, and the
# leading "-" ignores it if it is missing, so it cannot block a login.
unlock_keyring_at_login() {
    local file="${1:-/etc/pam.d/login}"

    if grep -qE '^[^#]*pam_gnome_keyring\.so' "$file"; then
        info "Already unlocks the keyring at login: $file"
        return
    fi
    sudo cp -a -- "$file" "$file.bak-$STAMP"
    info "Backed up: $file.bak-$STAMP"
    # Finish a copy first, so that the real file is never incomplete
    sudo cp -a -- "$file" "$file.new-$STAMP"
    sudo tee -a -- "$file.new-$STAMP" > /dev/null <<'PAM'

# Added by debian-install-sway.sh: unlock gnome-keyring with the login password
-auth    optional pam_gnome_keyring.so
-session optional pam_gnome_keyring.so auto_start
PAM
    sudo mv -T -- "$file.new-$STAMP" "$file"
    info "The login password now unlocks the keyring: $file"
}

# Chrome and Chromium pick their password store by desktop name and do not know
# that Sway has gnome-keyring, so they would save logins with little protection.
# Each launcher is a patched copy of the packaged one, refreshed on each run.
# chrome_use_keyring <launcher name> <program name>
chrome_use_keyring() {
    local packaged="/usr/share/applications/$1"
    local launcher="$DATA_HOME/applications/$1"
    local marker="# Generated by debian-install-sway.sh"

    [[ -f "$packaged" ]] || return 0
    if [[ -e "$launcher" || -L "$launcher" ]] && ! grep -qsxF "$marker" "$launcher"; then
        info "Left your own launcher alone: $launcher"
        info "  For saved logins, add --password-store=gnome-libsecret to its Exec lines"
        return 0
    fi
    mkdir -p -- "$(dirname -- "$launcher")"
    {
        printf '%s\n' "$marker"
        sed -E "s#^(Exec=([^ ]*/)?$2)( |\$)#\\1 --password-store=gnome-libsecret\\3#" "$packaged"
    } > "$launcher"
    info "Uses gnome-keyring: $launcher"
}

# brightness-udev lets the "video" group change the brightness
allow_brightness() {
    if [[ " $(id -nG "$USER_NAME") " == *" video "* ]]; then
        info "Already in the video group: $USER_NAME"
    else
        sudo usermod -aG video "$USER_NAME"
        info "Added $USER_NAME to the video group; applies at the next login"
    fi
    # Apply the permission now instead of at the next boot
    sudo udevadm trigger --action=add --subsystem-match=backlight
}

# Power button and lid. Applies in Sway and on the text consoles.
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

# NetworkManager ignores interfaces that are set up in /etc/network/interfaces.
# Only report them: moving one can cut the connection this script runs over.
check_network() {
    local names
    names="$(sudo find /etc/network/interfaces /etc/network/interfaces.d -type f \
        -exec awk '$1 == "iface" && $2 != "lo" { print $2 }' {} + 2> /dev/null | sort -u | paste -sd ' ')" || true
    [[ -n "$names" ]] || return 0
    info "Not managed by NetworkManager yet: $names"
    info "  They keep working as before. To move them, see \"Network\" in debian.md"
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
[[ "${ID:-}" == debian && "${VERSION_ID:-}" == 13 ]] ||
    die "this script is for Debian 13, found ${PRETTY_NAME:-unknown}."

USER_NAME="$(id -un)"
command -v sudo > /dev/null ||
    die "sudo is missing. Run: su -c 'apt-get install sudo && /usr/sbin/usermod -aG sudo $USER_NAME'
then log out and back in, and run this script again."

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
    XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}" WLR_BACKENDS=headless \
        sway --validate --config "$CONFIG_HOME/sway/config"
    info "Done. In Sway, reload with Super+Shift+C."
    exit 0
fi

info "Creating the standard folders, such as Downloads and Pictures"
xdg-user-dirs-update

info "Setting up saved logins"
unlock_keyring_at_login
chrome_use_keyring google-chrome.desktop google-chrome-stable
chrome_use_keyring chromium.desktop chromium

info "Allowing brightness changes"
allow_brightness

info "Setting the power button and lid"
set_power_button_and_lid

info "Checking the network setup"
check_network

info "Checking the Sway config"
# The runtime folder is missing if libpam-systemd was only installed just now
XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}" WLR_BACKENDS=headless \
    sway --validate --config "$CONFIG_HOME/sway/config"

info "Done. Log out, log in on the text console and type: sway"
