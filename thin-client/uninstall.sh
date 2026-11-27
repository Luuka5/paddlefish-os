#!/usr/bin/env bash
set -euo pipefail

readonly STATE_DIR="/var/lib/paddlefish-thin-client"
readonly ARMBIAN_ENV="/boot/armbianEnv.txt"
readonly OVERLAY_DIR="/boot/overlay-user"
readonly LEGACY_HOOK="/etc/profile.d/paddlefish-niri.sh"
readonly LEGACY_WRAPPER="/usr/libexec/paddlefish/niri-session"

DRY_RUN=0
PURGE_CONFIGS=0
CLEAN_TEMP=0
LIST_PACKAGES=0
TARGET_USER="${SUDO_USER:-}"

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

warn() {
    printf 'warning: %s\n' "$*" >&2
}

log() {
    printf '==> %s\n' "$*"
}

usage() {
    cat <<'EOF'
Usage: sudo ./uninstall.sh [options]

Removes files installed by thin-client/install.sh, including leftover
nwg-displays files from earlier installs, the Perideck-derived hardware
enablement files and their receipts. Packages and user configuration are kept
unless explicitly requested.

Options:
  --dry-run         Show what would be removed without changing anything
  --purge-configs   Remove copied niri, foot, fuzzel, GTK, WirePlumber and
                    kanshi configs
  --clean-temp      Remove leftover build and artifact directories
  --list-packages   Print package-review hints; does not remove packages
  --user USER       User whose niri service is stopped or whose configs are purged
  -h, --help        Show this help

Notes:
  APT holds created by install.sh (PIN_KERNEL=1) are NOT undone here. Use
  'apt-mark unhold <pkg>' or 'sudo armbian-config --cmd UPD001' manually.
EOF
}

run() {
    if (( DRY_RUN )); then
        printf 'would: '
        printf '%q ' "$@"
        printf '\n'
    else
        "$@"
    fi
}

require_root() {
    [[ "$(id -u)" -eq 0 ]] || die "run as root (sudo $0 ...)"
}

detect_target_user() {
    local user="${TARGET_USER:-}"
    if [[ -z "$user" || "$user" == "root" ]]; then
        user="$(awk -F: '$3 >= 1000 && $3 < 65534 { print $1; exit }' /etc/passwd)"
    fi
    [[ -n "$user" ]] || return 1
    printf '%s\n' "$user"
}

remove_file() {
    local path="$1"

    [[ -e "$path" || -L "$path" ]] || return 0

    if dpkg -S "$path" >/dev/null 2>&1; then
        warn "skipping package-owned file: $path"
        return 0
    fi

    log "Removing $path"
    run rm -f -- "$path"
}

remove_path() {
    local path="$1"

    [[ -e "$path" || -L "$path" ]] || return 0

    if dpkg -S "$path" >/dev/null 2>&1; then
        warn "skipping package-owned path: $path"
        return 0
    fi

    log "Removing $path"
    run rm -rf -- "$path"
}

remove_dir_if_empty() {
    local path="$1"

    [[ -d "$path" ]] || return 0

    if (( DRY_RUN )); then
        printf 'would: rmdir --ignore-fail-on-non-empty %q\n' "$path"
    else
        rmdir --ignore-fail-on-non-empty "$path" 2>/dev/null || true
    fi
}

restore_backup() {
    local path="$1"
    local pointer
    pointer="${STATE_DIR}/backup-$(basename -- "$path")"
    [[ -f "$pointer" ]] || return 0

    local backup=""
    IFS= read -r backup < "$pointer" || true
    [[ -n "$backup" && -f "$backup" ]] || return 0

    log "Restoring $path from $backup"
    run cp -a -- "$backup" "$path"
    run rm -f -- "$backup" "$pointer"
}

stop_niri_service() {
    local user="$1"

    [[ -n "$user" ]] || return 0

    log "Stopping niri user service for $user"
    if (( DRY_RUN )); then
        printf 'would: timeout 5s systemctl --user --machine=%s@.host stop niri.service\n' "$user"
        return 0
    fi

    timeout 5s systemctl --user --machine="${user}@.host" stop niri.service >/dev/null 2>&1 || true
}

stop_new_services() {
    local unit
    for unit in paddlefish-fan-profile.service paddlefish-display.service; do
        log "Disabling $unit"
        if (( DRY_RUN )); then
            printf 'would: systemctl disable --now %s\n' "$unit"
        else
            systemctl disable --now "$unit" >/dev/null 2>&1 || true
        fi
    done
    if (( ! DRY_RUN )); then
        systemctl daemon-reload >/dev/null 2>&1 || true
    fi
}

remove_receipt() {
    local name="$1"
    local receipt="${STATE_DIR}/receipt-${name}"
    [[ -f "$receipt" ]] || return 0

    local sum mode path actual actual_mode
    while read -r sum mode path; do
        [[ -n "$path" ]] || continue
        [[ -e "$path" ]] || continue
        if dpkg -S "$path" >/dev/null 2>&1; then
            warn "skipping package-owned file: $path"
            continue
        fi
        actual="$(sha256sum -- "$path" 2>/dev/null | awk '{print $1}' || true)"
        if [[ "$actual" != "$sum" ]]; then
            warn "keeping modified file (checksum differs): $path"
            continue
        fi
        actual_mode="$(stat -c '%a' -- "$path" 2>/dev/null || true)"
        if [[ "$actual_mode" != "$mode" ]]; then
            warn "keeping modified file (mode differs): $path"
            continue
        fi
        log "Removing $path"
        run rm -f -- "$path"
    done < "$receipt"

    log "Removing receipt $receipt"
    run rm -f -- "$receipt"
}

remove_overlay_names() {
    [[ -f "$ARMBIAN_ENV" ]] || return 0

    local -a drop=(
        perideck-usb0-host
        perideck-pcie-power
        perideck-pcie-gen2
        perideck-pcie-gen1
    )
    local value="" line name kept=""
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" == user_overlays=* ]]; then
            value="${line#user_overlays=}"
        fi
    done < "$ARMBIAN_ENV"
    [[ -n "$value" ]] || return 0

    for name in $value; do
        case " ${drop[*]} " in
            *" ${name} "*) ;;
            *) kept="${kept:+${kept} }${name}" ;;
        esac
    done
    [[ "$kept" != "$value" ]] || return 0

    if (( DRY_RUN )); then
        printf 'would: set user_overlays=%s in %s\n' "$kept" "$ARMBIAN_ENV"
        return 0
    fi

    local tmp
    tmp="$(mktemp /var/tmp/paddlefish-armbianEnv.XXXXXX)"
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" == user_overlays=* ]]; then
            if [[ -n "$kept" ]]; then
                printf 'user_overlays=%s\n' "$kept"
            else
                printf '# user_overlays= (paddlefish overlays removed)\n'
            fi
        else
            printf '%s\n' "$line"
        fi
    done < "$ARMBIAN_ENV" > "$tmp"
    install -m 0644 "$tmp" "$ARMBIAN_ENV"
    rm -f -- "$tmp"
    log "Removed paddlefish overlay names from $ARMBIAN_ENV"
}

installed_kernel() {
    local receipt="${STATE_DIR}/receipt-uhid"
    local kernel="" sum mode path
    if [[ -f "$receipt" ]]; then
        while read -r sum mode path; do
            if [[ "$path" == /lib/modules/*/updates/paddlefish/uhid.ko ]]; then
                kernel="${path#/lib/modules/}"
                kernel="${kernel%%/*}"
                break
            fi
        done < "$receipt"
    fi
    if [[ -n "$kernel" && -d "/lib/modules/${kernel}" ]]; then
        printf '%s\n' "$kernel"
    else
        uname -r
    fi
}

unload_uhid() {
    local kernel="$1" uhid_path resolved
    uhid_path="/lib/modules/${kernel}/updates/paddlefish/uhid.ko"
    [[ -f "$uhid_path" ]] || return 0
    resolved="$(modinfo -n uhid 2>/dev/null || true)"
    [[ "$resolved" == "$uhid_path" ]] || return 0
    if (( DRY_RUN )); then
        printf 'would: modprobe -r uhid\n'
    else
        modprobe -r uhid >/dev/null 2>&1 || true
    fi
}

remove_new_files() {
    stop_new_services

    local kernel name
    kernel="$(installed_kernel)"
    unload_uhid "$kernel"

    for name in fan display audio uhid usb-host nvme; do
        remove_receipt "$name"
    done

    if (( ! DRY_RUN )); then
        depmod -a "$kernel" >/dev/null 2>&1 || true
        if [[ "$kernel" != "$(uname -r)" ]]; then
            depmod -a "$(uname -r)" >/dev/null 2>&1 || true
        fi
    fi

    remove_overlay_names
    restore_backup /etc/bluetooth/input.conf
    remove_path /run/paddlefish-display
    remove_dir_if_empty /usr/local/lib/paddlefish/fan
    remove_dir_if_empty /usr/local/lib/paddlefish
    remove_dir_if_empty /usr/local/share/applications
    remove_dir_if_empty "$OVERLAY_DIR"
}

remove_stale_nwg_displays() {
    local path

    for path in \
        /usr/local/bin/*displays* \
        /usr/local/share/applications/*displays* \
        /usr/local/share/pixmaps/*displays* \
        /usr/local/share/licenses/*displays* \
        /usr/local/share/doc/*displays* \
        /usr/local/lib/python3*/dist-packages/*displays* \
        /usr/local/lib/python3*/site-packages/*displays* \
        "${STATE_DIR}"/nwg-displays-*; do
        remove_path "$path"
    done
}

remove_system_files() {
    local path

    for path in \
        /usr/bin/niri \
        /usr/bin/niri-session \
        /usr/lib/systemd/user/niri.service \
        /usr/lib/systemd/user/niri-shutdown.target \
        /usr/share/wayland-sessions/niri.desktop \
        /usr/share/xdg-desktop-portal/niri-portals.conf \
        "$LEGACY_HOOK" \
        "$LEGACY_WRAPPER"; do
        remove_file "$path"
    done

    remove_dir_if_empty /usr/libexec/paddlefish
}

remove_state() {
    [[ -e "$STATE_DIR" ]] || return 0

    log "Removing state directory $STATE_DIR"
    run rm -rf -- "$STATE_DIR"
}

remove_temp() {
    local path

    for path in /var/tmp/niri-build.* /var/tmp/nwg-displays-build.* /var/tmp/paddlefish-artifacts.* /var/tmp/paddlefish-armbianEnv.*; do
        [[ -e "$path" ]] || continue
        log "Removing temporary directory $path"
        run rm -rf -- "$path"
    done
}

purge_configs() {
    local user="$1"
    local target_home="$2"
    local root rel dir
    local -a roots=(/etc/skel)

    if [[ -n "$target_home" && -d "$target_home" ]]; then
        roots+=("$target_home")
    fi

    for root in "${roots[@]}"; do
        [[ -d "$root" ]] || continue

        for rel in \
            .config/niri/config.kdl \
            .config/foot/foot.ini \
            .config/fuzzel/fuzzel.ini \
            .config/gtk-3.0/settings.ini \
            .config/gtk-4.0/settings.ini \
            .config/kanshi/config \
            .config/wireplumber/wireplumber.conf.d/70-paddlefish-audio.conf; do
            remove_file "$root/$rel"
        done

        for dir in \
            .config/niri \
            .config/foot \
            .config/fuzzel \
            .config/gtk-3.0 \
            .config/gtk-4.0 \
            .config/kanshi \
            .config/wireplumber/wireplumber.conf.d \
            .config/wireplumber; do
            remove_dir_if_empty "$root/$dir"
        done
    done

    if [[ -z "$user" ]]; then
        warn "no regular user found; only /etc/skel configs were considered"
    fi
}

list_packages() {
    log "Packages are not removed automatically"
    cat <<'EOF'
Review APT_PACKAGES and BUILD_PACKAGES in thin-client/install.sh before
removing anything, because some packages may be used by the rest of the system.

Runtime packages most likely added by this installer:
  foot fuzzel firefox-esr wdisplays kanshi fonts-firacode fonts-dejavu-core fontconfig
  libgl1-mesa-dri libegl1 libegl-mesa0 libgbm1 libxcb-dri2-0 libxcb-dri3-0
  libxcb-present0 libxcb-randr0 libxcb-shm0 libxcb-sync1 libxcb-xfixes0
  libxcb1 libx11-xcb1 libxshmfence1 libdisplay-info2 libseat1 libinput10
  libxkbcommon0 libwayland-server0 libwayland-client0 libpixman-1-0
  libcairo2 libpango-1.0-0 libglib2.0-0t64 libpipewire-0.3-0 libdbus-1-3
  libudev1 libdrm2 network-manager wpasupplicant wireless-regdb
  polkitd libpam-systemd pipewire pipewire-pulse wireplumber curl kmod
  bluez blueman lxpolkit mako-notifier libspa-0.2-bluetooth
  librsvg2-common libgtk-3-bin at-spi2-core adwaita-icon-theme
  xdg-desktop-portal xdg-desktop-portal-gtk python3

wdisplays and kanshi are installed from Debian trixie APT, not from source.
  They are kept by this script; remove them with apt if you no longer need them.

Leftover nwg-displays files from earlier installs are removed by this script.

The Perideck-derived artifacts (uhid.ko, DT overlays, fan profile, WirePlumber
  rule, display helper) are individual files tracked by receipts in
  /var/lib/paddlefish-thin-client, not APT packages. They are removed above.

APT holds created by install.sh (PIN_KERNEL=1) are NOT undone by this script;
  remove them manually with apt-mark unhold or armbian-config --cmd UPD001.
EOF
}

parse_args() {
    while (($#)); do
        case "$1" in
            --dry-run)
                DRY_RUN=1
                ;;
            --purge-configs)
                PURGE_CONFIGS=1
                ;;
            --clean-temp)
                CLEAN_TEMP=1
                ;;
            --list-packages)
                LIST_PACKAGES=1
                ;;
            --user)
                [[ $# -ge 2 ]] || die "--user requires an argument"
                TARGET_USER="$2"
                shift
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                die "unknown argument: $1"
                ;;
        esac
        shift
    done
}

main() {
    local user target_home

    parse_args "$@"

    if (( LIST_PACKAGES )); then
        list_packages
        exit 0
    fi

    require_root

    user="$(detect_target_user || true)"
    if [[ -n "$user" ]]; then
        id -u "$user" >/dev/null 2>&1 || die "user not found: $user"
        target_home="$(getent passwd "$user" | awk -F: '{print $6}')"
        stop_niri_service "$user"
    else
        target_home=""
    fi

    remove_system_files
    remove_stale_nwg_displays
    remove_new_files
    remove_state

    if (( CLEAN_TEMP )); then
        remove_temp
    fi

    if (( PURGE_CONFIGS )); then
        purge_configs "$user" "$target_home"
    fi

    if (( DRY_RUN )); then
        log "Dry run complete; nothing was changed"
    else
        log "Uninstall complete"
    fi
    log "Packages were not removed; use --list-packages for review hints"
}

main "$@"
