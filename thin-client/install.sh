#!/usr/bin/env bash
set -euo pipefail

# ---------------------------------------------------------------------------
# Baked-in configuration. There are no command-line options: every choice is
# fixed here. Edit the constants and re-run to change behaviour.
# ---------------------------------------------------------------------------
readonly NIRI_VERSION="26.04"
readonly NIRI_TAG="v${NIRI_VERSION}"
readonly NIRI_COMMIT="8ed0da44d974c32c6877d2f4630c314da0717ecb"
readonly NIRI_SOURCE_URL="https://github.com/niri-wm/niri/archive/refs/tags/${NIRI_TAG}.tar.gz"
readonly NIRI_SOURCE_SHA256="134c602d8e0d53413a52d6cd58f9ce7e79a07d03288ee0a51ba1abd5db1b1ad9"
readonly NIRI_VENDOR_URL="https://github.com/niri-wm/niri/releases/download/${NIRI_TAG}/niri-${NIRI_VERSION}-vendored-dependencies.tar.xz"
readonly NIRI_VENDOR_SHA256="407c525cd78710e72455c48741756857ca47dc32910a42f82cd40992a34beed6"
readonly SMITHAY_REV="ff5fa7df392cecfba049ffed55cdaa4e98a8e7ef"

# Perideck artifacts are fetched as pinned raw files, checksum-verified below.
# No Perideck script is fetched at runtime: all copied scripts live in assets/.
readonly PERIDECK_COMMIT="7b0f997163f26f87c0d7451225d1f3a03f8ae364"
readonly PERIDECK_RAW="https://raw.githubusercontent.com/kotXio/Perideck/${PERIDECK_COMMIT}"
readonly KERNEL="6.6.98-vendor-sun60iw2"
readonly BOARD_MODEL="Orange Pi Zero 3W"
# Informational only: Perideck's 26.8.3 build-reproducibility guard, not a
# module-loadability test. A rolling 26.8.x image legitimately differs.
readonly UHID_CONFIG_SHA256="2f703bb73b93c2600cfc62354ed7ce9588821d7d7c201b5dc11ef82f60cfd46f"

# Optional hardware exceptions. No NVMe drive is installed on this board:
# the overlays are copied into assets/ but never downloaded or enabled.
readonly ENABLE_NVME=0
# 1 = warn loudly and skip kernel-pinned hardware on a hard kernel mismatch
#     (uname -r / board model). 0 = warn but still attempt it; the
#     modinfo/modprobe guards in install_uhid() remain authoritative.
readonly STRICT_KERNEL_CHECK=1
# 1 = apt-mark hold the Armbian kernel/firmware packages to stop the pinned
#     kernel from being upgraded by apt. 0 = leave apt state untouched.
readonly PIN_KERNEL=0

readonly UHID_ARTIFACT="binaries/uhid/${KERNEL}-arm64/uhid.ko"
readonly UHID_SHA256="e7783067b8a74d191e9c86acf14d205057075e968084b0d9f9ab3f5eb17aa3c6"
readonly USB_HOST_ARTIFACT="binaries/usb-host/${KERNEL}/perideck-usb0-host.dtbo"
readonly USB_HOST_SHA256="e2aedd4da405220d49cf4e5b2b11488ab0393f66f9c9623d10084721b1c739f8"
# Recorded for provenance only; used when ENABLE_NVME=1.
readonly NVME_POWER_SHA256="0e7d69a725b06c10a0d32efd24962d03fd410aa5edb520aa4240c592d1bc9cd5"
readonly NVME_GEN2_SHA256="ea695a74c405d4cae78c2b9a9492409e48bbde39d63f92613d54eae400f52410"
readonly NVME_GEN1_SHA256="595bb21979c9e488ebc34814fa32f0d3b02530b502d4ee8f1797a0ea3cd21448"

readonly STATE_DIR="/var/lib/paddlefish-thin-client"
readonly ARMBIAN_ENV="/boot/armbianEnv.txt"
readonly OVERLAY_DIR="/boot/overlay-user"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR

readonly APT_PACKAGES=(
    ca-certificates
    openssh-client
    procps
    curl
    kmod
    foot
    fuzzel
    firefox-esr
    wdisplays
    kanshi
    fonts-firacode
    fonts-dejavu-core
    fontconfig
    libgl1-mesa-dri
    libegl1
    libegl-mesa0
    libgbm1
    libxcb-dri2-0
    libxcb-dri3-0
    libxcb-present0
    libxcb-randr0
    libxcb-shm0
    libxcb-sync1
    libxcb-xfixes0
    libxcb1
    libx11-xcb1
    libxshmfence1
    libdisplay-info2
    libseat1
    libinput10
    libxkbcommon0
    libwayland-server0
    libwayland-client0
    libpixman-1-0
    libcairo2
    libpango-1.0-0
    libglib2.0-0t64
    libpipewire-0.3-0
    libdbus-1-3
    libudev1
    libdrm2
    bluez
    blueman
    lxpolkit
    mako-notifier
    libspa-0.2-bluetooth
    network-manager
    wpasupplicant
    wireless-regdb
    polkitd
    libpam-systemd
    pavucontrol
    pipewire
    pipewire-pulse
    wireplumber
    dbus-user-session
    xdg-desktop-portal-gtk
    adwaita-icon-theme
    librsvg2-common
    libgtk-3-bin
    at-spi2-core
    python3
)

readonly BUILD_PACKAGES=(
    curl
    git
    xz-utils
    gcc
    clang
    pkg-config
    wayland-protocols
    libudev-dev
    libgbm-dev
    libxkbcommon-dev
    libegl1-mesa-dev
    libwayland-dev
    libinput-dev
    libdbus-1-dev
    libsystemd-dev
    libseat-dev
    libpipewire-0.3-dev
    libpango1.0-dev
    libdisplay-info-dev
    libadwaita-1-dev
    libcairo2-dev
    libclang-dev
)

export DEBIAN_FRONTEND=noninteractive
export RUSTUP_HOME="/usr/local/rustup"
export CARGO_HOME="/usr/local/cargo"
export PATH="${CARGO_HOME}/bin:${PATH}"

HARDWARE_OK=1
MISMATCH_REASONS=()
CONFIG_HASH_DIFFERS=0
PINNED_PACKAGES=()
declare -A PERMISSIVE_DIRS=()
ARTIFACT_DIR=""
BUILD_DIR=""
TARGET_USER=""
TARGET_HOME=""
TARGET_GROUP=""

log() {
    printf '==> %s\n' "$*"
}

warn() {
    printf 'warning: %s\n' "$*" >&2
}

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

cleanup() {
    [[ -z "${BUILD_DIR}" ]] || rm -rf -- "$BUILD_DIR"
    [[ -z "${ARTIFACT_DIR}" ]] || rm -rf -- "$ARTIFACT_DIR"
}

trap cleanup EXIT

require_root() {
    [[ "$(id -u)" -eq 0 ]] || die "run this script as root (sudo ./install.sh)"
}

require_arm64() {
    case "$(uname -m)" in
        aarch64|arm64) ;;
        *) die "this installer targets arm64 (Orange Pi Zero 3W); found $(uname -m)" ;;
    esac
}

require_armbian() {
    [[ -r /etc/armbian-release ]] || die "this installer expects an Armbian image (/etc/armbian-release is missing)"
}

warn_kernel_mismatch() {
    warn "===================================================================="
    warn " KERNEL MISMATCH - optional hardware enablement is affected"
    warn "===================================================================="
    local reason
    for reason in "${MISMATCH_REASONS[@]}"; do
        warn "  - ${reason}"
    done
    warn "Perideck's uhid.ko / DT overlays / fan profile target Armbian 26.8.3"
    warn "with kernel ${KERNEL}. This branch targets the rolling 26.8.x image."
    warn "No mismatched module will be force-loaded. The niri/foot/fuzzel/"
    warn "firefox-esr base install will continue. See README.md (Kernel mismatch)."
    warn "===================================================================="
}

warn_config_hash() {
    warn "CONFIG HASH DIFFERS (informational, non-blocking):"
    warn "  /boot/config-$(uname -r) does not match Perideck's pinned 26.8.3 config ${UHID_CONFIG_SHA256}."
    warn "  Expected on rolling 26.8.x. Module ABI is checked by modinfo/modprobe in install_uhid()."
}

check_platform() {
    # shellcheck disable=SC1091
    . /etc/os-release
    if [[ "${ID:-}" != "debian" || "${VERSION_CODENAME:-}" != "trixie" ]]; then
        warn "tested with Armbian Debian 13 (trixie); continuing on ${PRETTY_NAME:-unknown}"
    fi

    local model=""
    if [[ -r /proc/device-tree/model ]]; then
        model="$(tr -d '\0' < /proc/device-tree/model)"
    fi
    if [[ -n "$model" && "$model" != "$BOARD_MODEL" ]]; then
        die "this installer targets ${BOARD_MODEL}; found ${model}"
    fi

    local running
    running="$(uname -r)"
    if [[ "$running" != "$KERNEL" ]]; then
        MISMATCH_REASONS+=("running kernel ${running} does not match the pinned ${KERNEL}")
    fi

    local config
    config="$(find /boot -maxdepth 1 -name "config-${running}" -print -quit 2>/dev/null || true)"
    if [[ -z "$config" ]]; then
        warn "no /boot/config-${running} found; cannot compare with the pinned 26.8.3 kernel config"
    else
        local actual
        actual="$(sha256sum "$config" | awk '{print $1}')"
        if [[ "$actual" != "$UHID_CONFIG_SHA256" ]]; then
            CONFIG_HASH_DIFFERS=1
            warn_config_hash
            warn "  current: ${actual}"
        fi
    fi

    if ((${#MISMATCH_REASONS[@]})); then
        warn_kernel_mismatch
        if (( STRICT_KERNEL_CHECK )); then
            HARDWARE_OK=0
            warn "STRICT_KERNEL_CHECK=1: skipping kernel-pinned hardware enablement (fan, UHID, overlays)."
        else
            warn "STRICT_KERNEL_CHECK=0: continuing anyway; modinfo/modprobe guards are authoritative"
        fi
    fi
}

apt_update() {
    apt-get update
}

pin_kernel_packages() {
    (( PIN_KERNEL )) || return 0

    log "Pinning Armbian kernel/firmware packages (PIN_KERNEL=1)"
    local pattern pkg held
    for pattern in \
        'linux-image-*' \
        'linux-dtb-*' \
        'linux-headers-*' \
        'linux-u-boot-*' \
        'armbian-bsp*' \
        'armbian-firmware' \
        'armbian-firmware-full'; do
        while IFS= read -r pkg; do
            [[ -n "$pkg" ]] || continue
            case " ${PINNED_PACKAGES[*]} " in
                *" ${pkg} "*) ;;
                *) PINNED_PACKAGES+=("$pkg") ;;
            esac
        done < <(dpkg-query -W -f='${Package}\n' "$pattern" 2>/dev/null || true)
    done

    if ((${#PINNED_PACKAGES[@]} == 0)); then
        warn "no kernel/firmware packages found to hold"
        return 0
    fi

    apt-mark hold "${PINNED_PACKAGES[@]}"
    held="$(apt-mark showhold)"
    for pkg in "${PINNED_PACKAGES[@]}"; do
        [[ "$held" == *"$pkg"* ]] || warn "package was not held: $pkg"
    done
    printf '%s\n' "$held" > "${STATE_DIR}/held-packages"
    log "Held ${#PINNED_PACKAGES[@]} package(s); list in ${STATE_DIR}/held-packages"
    log "To undo: apt-mark unhold <pkg> or sudo armbian-config --cmd UPD001"
}

install_runtime_packages() {
    log "Installing runtime packages"
    apt-get install -y --no-install-recommends "${APT_PACKAGES[@]}"
    apt-get clean
}

install_build_packages() {
    log "Installing niri build packages"
    apt-get install -y --no-install-recommends "${BUILD_PACKAGES[@]}"
    apt-get clean
}

enable_user_services() {
    log "Enabling PipeWire user services for all users"
    systemctl --global enable pipewire.socket pipewire-pulse.socket wireplumber.service
}

enable_bluetooth() {
    log "Enabling Bluetooth service"
    systemctl enable --now bluetooth.service || warn "could not enable Bluetooth service"
}

install_rust() {
    if [[ ! -x "${CARGO_HOME}/bin/cargo" ]]; then
        log "Installing Rust (stable)"
        curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable --no-modify-path
    fi

    export PATH="${CARGO_HOME}/bin:${PATH}"

    local version major minor
    version="$(rustc --version | awk '{print $2}')"
    IFS=. read -r major minor _ <<< "$version"
    if (( major < 1 || (major == 1 && minor < 85) )); then
        die "Rust 1.85 or newer is required; found $version"
    fi
}

download() {
    local url="$1"
    local dest="$2"
    curl -fL --retry 3 --retry-delay 2 --connect-timeout 20 -o "$dest" "$url"
}

verify_sha256() {
    local file="$1"
    local expected="$2"
    local actual
    actual="$(sha256sum "$file" | awk '{print $1}')"
    [[ "$actual" == "$expected" ]] || die "checksum mismatch for $file: expected $expected, got $actual"
}

niri_binary_installed() {
    [[ -x /usr/bin/niri ]] &&
    [[ -f "${STATE_DIR}/niri-${NIRI_VERSION}" ]]
}

niri_files_installed() {
    [[ -x /usr/bin/niri-session ]] &&
    [[ -f /usr/lib/systemd/user/niri.service ]] &&
    [[ -f /usr/lib/systemd/user/niri-shutdown.target ]] &&
    [[ -f /usr/share/wayland-sessions/niri.desktop ]] &&
    [[ -f /usr/share/xdg-desktop-portal/niri-portals.conf ]]
}

install_niri() {
    if niri_binary_installed && niri_files_installed; then
        log "niri ${NIRI_VERSION} is already installed"
        return
    fi

    local need_build=0
    if ! niri_binary_installed; then
        need_build=1
        install_build_packages
        install_rust
    fi

    BUILD_DIR="$(mktemp -d /var/tmp/niri-build.XXXXXX)"
    local source_archive="${BUILD_DIR}/niri-source.tar.gz"
    local vendor_archive="${BUILD_DIR}/niri-vendor.tar.xz"
    local source_dir="${BUILD_DIR}/source"

    log "Downloading niri ${NIRI_VERSION} source"
    download "$NIRI_SOURCE_URL" "$source_archive"
    verify_sha256 "$source_archive" "$NIRI_SOURCE_SHA256"

    mkdir -p "$source_dir"
    tar -xzf "$source_archive" -C "$source_dir" --strip-components=1

    if (( need_build )); then
        log "Downloading niri ${NIRI_VERSION} vendored dependencies"
        download "$NIRI_VENDOR_URL" "$vendor_archive"
        verify_sha256 "$vendor_archive" "$NIRI_VENDOR_SHA256"
        tar -xJf "$vendor_archive" -C "$source_dir"

        mkdir -p "$source_dir/.cargo"
        cat > "$source_dir/.cargo/config.toml" <<EOF
[source.crates-io]
replace-with = "vendored-sources"

[source."git+https://github.com/Smithay/smithay.git?rev=${SMITHAY_REV}"]
git = "https://github.com/Smithay/smithay.git"
rev = "${SMITHAY_REV}"
replace-with = "vendored-sources"

[source.vendored-sources]
directory = "vendor"
EOF

        log "Building niri ${NIRI_VERSION} (${NIRI_COMMIT:0:12}); this can take a while"
        (
            cd "$source_dir"
            NIRI_BUILD_COMMIT="$NIRI_COMMIT" cargo build --release --frozen -p niri
        )
    fi

    install -d -m 0755 \
        /usr/bin \
        /usr/share/wayland-sessions \
        /usr/share/xdg-desktop-portal \
        /usr/lib/systemd/user

    if (( need_build )); then
        install -m 0755 "$source_dir/target/release/niri" /usr/bin/niri
        printf '%s\n' "$NIRI_COMMIT" > "${STATE_DIR}/niri-${NIRI_VERSION}"
    fi

    install -m 0755 "$source_dir/resources/niri-session" /usr/bin/niri-session
    install -m 0644 "$source_dir/resources/niri.desktop" /usr/share/wayland-sessions/niri.desktop
    install -m 0644 "$source_dir/resources/niri-portals.conf" /usr/share/xdg-desktop-portal/niri-portals.conf
    install -m 0644 "$source_dir/resources/niri.service" /usr/lib/systemd/user/niri.service
    install -m 0644 "$source_dir/resources/niri-shutdown.target" /usr/lib/systemd/user/niri-shutdown.target

    log "Installed niri ${NIRI_VERSION}"
}

find_library() {
    ldconfig -p | awk -v name="$1" '$1 == name { print $NF; exit }'
}

verify_runtime_dependencies() {
    local -A lib_packages=(
        [libEGL.so.1]=libegl1
        [libEGL_mesa.so.0]=libegl-mesa0
        [libxcb-dri2.so.0]=libxcb-dri2-0
        [libwayland-server.so.0]=libwayland-server0
        [libwayland-client.so.0]=libwayland-client0
        [libseat.so.1]=libseat1
        [libdisplay-info.so.2]=libdisplay-info2
        [libgbm.so.1]=libgbm1
        [libinput.so.10]=libinput10
        [libxkbcommon.so.0]=libxkbcommon0
        [libpipewire-0.3.so.0]=libpipewire-0.3-0
        [libpixman-1.so.0]=libpixman-1-0
        [libpango-1.0.so.0]=libpango-1.0-0
        [libcairo.so.2]=libcairo2
        [libglib-2.0.so.0]=libglib2.0-0t64
        [libdbus-1.so.3]=libdbus-1-3
        [libudev.so.1]=libudev1
        [libdrm.so.2]=libdrm2
    )
    local -A missing_packages=()
    local lib path dep
    local missing=0

    log "Verifying niri runtime dependencies"

    for lib in "${!lib_packages[@]}"; do
        path="$(find_library "$lib")"
        if [[ -z "$path" ]]; then
            warn "missing runtime library: $lib (package: ${lib_packages[$lib]})"
            missing_packages["${lib_packages[$lib]}"]=1
            missing=1
            continue
        fi

        while IFS= read -r dep; do
            [[ -n "$dep" ]] || continue
            warn "missing dependency of ${path}: $dep"
            missing=1
        done < <(ldd "$path" 2>/dev/null | awk '/not found/ { print $1 }')
    done

    while IFS= read -r dep; do
        [[ -n "$dep" ]] || continue
        warn "missing dependency of /usr/bin/niri: $dep"
        missing=1
    done < <(ldd /usr/bin/niri 2>/dev/null | awk '/not found/ { print $1 }')

    local pkg
    for pkg in librsvg2-common at-spi2-core libspa-0.2-bluetooth blueman mako-notifier; do
        if ! dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q 'install ok installed'; then
            warn "missing runtime package: $pkg"
            missing_packages["$pkg"]=1
            missing=1
        fi
    done

    if (( missing )); then
        if ((${#missing_packages[@]})); then
            warn "install these packages: ${!missing_packages[*]}"
        fi
        die "runtime dependency check failed"
    fi

    log "Runtime dependency check passed"
}

validate_config() {
    log "Validating the niri configuration"
    /usr/bin/niri validate --config "${SCRIPT_DIR}/config/niri/config.kdl"
}

copy_config() {
    local src="$1"
    local dest="$2"
    local owner="${3:-root}"
    local group="${4:-root}"
    local mode="${5:-0644}"
    install -D -m "$mode" -o "$owner" -g "$group" "$src" "$dest"
}

copy_config_if_missing() {
    local src="$1"
    local dest="$2"
    local owner="${3:-root}"
    local group="${4:-root}"
    local mode="${5:-0644}"

    if [[ -e "$dest" ]]; then
        return 0
    fi

    copy_config "$src" "$dest" "$owner" "$group" "$mode"
}

detect_target_user() {
    local user="${SUDO_USER:-}"
    if [[ -z "$user" || "$user" == "root" ]]; then
        user="$(awk -F: '$3 >= 1000 && $3 < 65534 { print $1; exit }' /etc/passwd)"
    fi
    [[ -n "$user" ]] || return 1
    printf '%s\n' "$user"
}

install_configs() {
    log "Installing desktop configuration"

    copy_config "${SCRIPT_DIR}/config/niri/config.kdl" /etc/skel/.config/niri/config.kdl
    copy_config "${SCRIPT_DIR}/config/foot/foot.ini" /etc/skel/.config/foot/foot.ini
    copy_config "${SCRIPT_DIR}/config/fuzzel/fuzzel.ini" /etc/skel/.config/fuzzel/fuzzel.ini
    copy_config "${SCRIPT_DIR}/config/gtk-3.0/settings.ini" /etc/skel/.config/gtk-3.0/settings.ini
    copy_config "${SCRIPT_DIR}/config/gtk-4.0/settings.ini" /etc/skel/.config/gtk-4.0/settings.ini
    copy_config_if_missing "${SCRIPT_DIR}/assets/kanshi/config" /etc/skel/.config/kanshi/config

    if [[ -n "${TARGET_USER}" && -n "${TARGET_HOME}" && -d "${TARGET_HOME}" ]]; then
        local dir
        install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" "${TARGET_HOME}/.config"
        for dir in niri foot fuzzel gtk-3.0 gtk-4.0 kanshi; do
            install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" "${TARGET_HOME}/.config/${dir}"
        done

        copy_config "${SCRIPT_DIR}/config/niri/config.kdl" "${TARGET_HOME}/.config/niri/config.kdl" "$TARGET_USER" "$TARGET_GROUP"
        copy_config "${SCRIPT_DIR}/config/foot/foot.ini" "${TARGET_HOME}/.config/foot/foot.ini" "$TARGET_USER" "$TARGET_GROUP"
        copy_config "${SCRIPT_DIR}/config/fuzzel/fuzzel.ini" "${TARGET_HOME}/.config/fuzzel/fuzzel.ini" "$TARGET_USER" "$TARGET_GROUP"
        copy_config "${SCRIPT_DIR}/config/gtk-3.0/settings.ini" "${TARGET_HOME}/.config/gtk-3.0/settings.ini" "$TARGET_USER" "$TARGET_GROUP"
        copy_config "${SCRIPT_DIR}/config/gtk-4.0/settings.ini" "${TARGET_HOME}/.config/gtk-4.0/settings.ini" "$TARGET_USER" "$TARGET_GROUP"
        copy_config_if_missing "${SCRIPT_DIR}/assets/kanshi/config" "${TARGET_HOME}/.config/kanshi/config" "$TARGET_USER" "$TARGET_GROUP"

        install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" "${TARGET_HOME}/Pictures"
        install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" "${TARGET_HOME}/Pictures/Screenshots"
    else
        warn "no regular user found; only /etc/skel was populated"
    fi
}

remove_stale_nwg_displays() {
    log "Checking for stale nwg-displays files from earlier installs"
    local pattern path removed=0
    local -a matches=()

    for pattern in \
        '/usr/local/bin/*displays*' \
        '/usr/local/share/applications/*displays*' \
        '/usr/local/share/pixmaps/*displays*' \
        '/usr/local/share/licenses/*displays*' \
        '/usr/local/share/doc/*displays*' \
        '/usr/local/lib/python3*/dist-packages/*displays*' \
        '/usr/local/lib/python3*/site-packages/*displays*' \
        "${STATE_DIR}/nwg-displays-*"; do
        mapfile -t matches < <(compgen -G "$pattern" || true)
        for path in "${matches[@]}"; do
            [[ -e "$path" || -L "$path" ]] || continue
            if dpkg -S "$path" >/dev/null 2>&1; then
                warn "skipping package-owned file: $path"
                continue
            fi
            log "Removing $path"
            rm -rf -- "$path"
            removed=1
        done
    done

    (( removed )) || log "No stale nwg-displays files found"
}

# ---------------------------------------------------------------------------
# Copied Perideck safety patterns: symlink/ownership guards and receipts.
# ---------------------------------------------------------------------------

safe_parent() {
    local path="$1"
    local parent mode nearest=""
    parent="$(dirname -- "$path")"
    while [[ "$parent" != "/" && "$(dirname -- "$parent")" != "/" ]]; do
        if [[ -L "$parent" ]]; then
            die "refusing symlinked system directory: $parent"
        fi
        if [[ -e "$parent" ]]; then
            [[ "$(stat -c '%u' -- "$parent")" == "0" ]] || die "system path not root-owned: $parent"
            if [[ -z "$nearest" ]]; then
                nearest="$parent"
            fi
            mode="$(stat -c '%a' -- "$parent")"
            (( (8#${mode} & 8#002) == 0 )) || die "system path is world writable: $parent"
        fi
        parent="$(dirname -- "$parent")"
    done

    if [[ "$parent" != "/" && -e "$parent" && ! -L "$parent" ]]; then
        [[ "$(stat -c '%u' -- "$parent")" == "0" ]] || die "system path not root-owned: $parent"
        mode="$(stat -c '%a' -- "$parent")"
        if (( (8#${mode} & 8#022) != 0 )); then
            PERMISSIVE_DIRS["$parent"]="$mode"
        fi
    fi

    if [[ -n "$nearest" ]]; then
        mode="$(stat -c '%a' -- "$nearest")"
        (( (8#${mode} & 8#022) == 0 )) || die "system path is group/world writable: $nearest"
    fi
}

write_receipt() {
    local name="$1"
    shift
    local receipt="${STATE_DIR}/receipt-${name}"
    local path sum mode
    : > "$receipt"
    for path in "$@"; do
        [[ -e "$path" ]] || continue
        sum="$(sha256sum -- "$path" | awk '{print $1}')"
        mode="$(stat -c '%a' -- "$path")"
        printf '%s  %s  %s\n' "$sum" "$mode" "$path" >> "$receipt"
    done
    chmod 0600 "$receipt"
}

backup_file() {
    local path="$1"
    [[ -f "$path" ]] || return 0
    local pointer backup=""
    pointer="${STATE_DIR}/backup-$(basename -- "$path")"
    if [[ -f "$pointer" ]]; then
        IFS= read -r backup < "$pointer" || true
        if [[ -n "$backup" && -f "$backup" ]]; then
            log "Reusing existing backup ${backup}"
            return 0
        fi
    fi
    backup="${path}.before-paddlefish-$(date +%Y%m%d%H%M%S)"
    cp -a -- "$path" "$backup"
    printf '%s\n' "$backup" > "$pointer"
    log "Backed up ${path} -> ${backup}"
}

merge_user_overlays() {
    local -a names=("$@")
    local value="" line found=0 name tmp
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" == user_overlays=* ]]; then
            value="${line#user_overlays=}"
            found=1
        fi
    done < "$ARMBIAN_ENV"

    for name in "${names[@]}"; do
        case " ${value} " in
            *" ${name} "*) ;;
            *) value="${value:+${value} }${name}" ;;
        esac
    done

    tmp="${ARTIFACT_DIR}/armbianEnv.txt.new"
    : > "$tmp"
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" == user_overlays=* ]]; then
            printf 'user_overlays=%s\n' "$value" >> "$tmp"
        else
            printf '%s\n' "$line" >> "$tmp"
        fi
    done < "$ARMBIAN_ENV"
    (( found )) || printf 'user_overlays=%s\n' "$value" >> "$tmp"
    install -m 0644 "$tmp" "$ARMBIAN_ENV"
    log "user_overlays=${value}"
}

ensure_artifact_dir() {
    if [[ -z "${ARTIFACT_DIR}" ]]; then
        ARTIFACT_DIR="$(mktemp -d /var/tmp/paddlefish-artifacts.XXXXXX)"
    fi
}

download_artifact() {
    local rel="$1"
    local expected="$2"
    local dest="$3"
    log "Fetching ${rel}"
    download "${PERIDECK_RAW}/${rel}" "$dest"
    verify_sha256 "$dest" "$expected"
}

download_artifacts() {
    ensure_artifact_dir
    log "Downloading pinned Perideck artifacts (commit ${PERIDECK_COMMIT:0:12})"
    if [[ -f "${ARTIFACT_DIR}/uhid.ko" ]]; then
        verify_sha256 "${ARTIFACT_DIR}/uhid.ko" "$UHID_SHA256"
    else
        download_artifact "$UHID_ARTIFACT" "$UHID_SHA256" "${ARTIFACT_DIR}/uhid.ko"
    fi
    download_artifact "$USB_HOST_ARTIFACT" "$USB_HOST_SHA256" "${ARTIFACT_DIR}/perideck-usb0-host.dtbo"
    if (( ENABLE_NVME )); then
        download_artifact "binaries/nvme/${KERNEL}/perideck-pcie-power.dtbo" "$NVME_POWER_SHA256" "${ARTIFACT_DIR}/perideck-pcie-power.dtbo"
        download_artifact "binaries/nvme/${KERNEL}/perideck-pcie-gen2.dtbo" "$NVME_GEN2_SHA256" "${ARTIFACT_DIR}/perideck-pcie-gen2.dtbo"
        download_artifact "binaries/nvme/${KERNEL}/perideck-pcie-gen1.dtbo" "$NVME_GEN1_SHA256" "${ARTIFACT_DIR}/perideck-pcie-gen1.dtbo"
    fi
}

install_fan() {
    log "Installing the 50 C fan profile"
    local script="/usr/local/lib/paddlefish/fan/fan_profile.py"
    local unit="/etc/systemd/system/paddlefish-fan-profile.service"
    safe_parent "$script"
    safe_parent "$unit"
    install -D -m 0644 "${SCRIPT_DIR}/assets/bin/fan_profile.py" "$script"
    install -D -m 0644 "${SCRIPT_DIR}/assets/systemd/paddlefish-fan-profile.service" "$unit"
    systemctl daemon-reload
    systemctl enable --now paddlefish-fan-profile.service || warn "fan profile service activation failed; check systemctl status"
    write_receipt fan "$script" "$unit"
}

install_uhid() {
    log "Ensuring UHID support for Bluetooth HID devices"
    local conf="/etc/modules-load.d/paddlefish-uhid.conf"
    local dest
    dest="/lib/modules/$(uname -r)/updates/paddlefish/uhid.ko"
    local autoload="${SCRIPT_DIR}/assets/modules-load.d/paddlefish-uhid.conf"
    local existing
    existing="$(modinfo -n uhid 2>/dev/null || true)"

    safe_parent "$conf"

    if [[ -e /dev/uhid ]]; then
        log "UHID is already active (/dev/uhid exists); keeping it"
        install -D -m 0644 "$autoload" "$conf"
        write_receipt uhid "$conf"
        return 0
    fi

    if [[ -n "$existing" && "$existing" != "$dest" ]]; then
        log "Using the existing uhid module (${existing})"
        install -D -m 0644 "$autoload" "$conf"
        modprobe uhid 2>/dev/null || warn "could not load uhid now; it will load at the next boot"
        write_receipt uhid "$conf"
        return 0
    fi

    if [[ "$existing" == "$dest" && -f "$dest" ]]; then
        install -D -m 0644 "$autoload" "$conf"
        modprobe uhid 2>/dev/null || warn "could not load uhid now; it will load at the next boot"
        write_receipt uhid "$dest" "$conf"
        return 0
    fi

    if (( ! HARDWARE_OK )); then
        warn "no uhid module in the running kernel and kernel-pinned hardware was skipped; Bluetooth HID/HoG devices may not work"
        return 0
    fi

    ensure_artifact_dir
    local ko="${ARTIFACT_DIR}/uhid.ko"
    if [[ -f "$ko" ]]; then
        verify_sha256 "$ko" "$UHID_SHA256"
    else
        download_artifact "$UHID_ARTIFACT" "$UHID_SHA256" "$ko"
    fi

    local vermagic
    vermagic="$(modinfo -F vermagic "$ko" 2>/dev/null || true)"
    [[ "$vermagic" == *"$KERNEL"* ]] || die "downloaded uhid.ko vermagic does not match ${KERNEL}: ${vermagic:-unknown}"

    safe_parent "$dest"
    install -D -m 0644 "$ko" "$dest"
    install -D -m 0644 "$autoload" "$conf"
    depmod -a "$(uname -r)"

    local resolved
    resolved="$(modinfo -n uhid 2>/dev/null || true)"
    [[ "$resolved" == "$dest" ]] || die "uhid did not resolve to the installed module (got ${resolved:-none})"
    modprobe -n -b -v uhid >/dev/null 2>&1 || die "modprobe plan check failed for uhid"
    modprobe uhid 2>/dev/null || warn "could not load uhid now; it will load at the next boot"

    write_receipt uhid "$dest" "$conf"
    log "Installed uhid.ko from the pinned Perideck artifact"
}

install_usb_host_overlay() {
    log "Installing the USB-C power-port host overlay"
    [[ -f "$ARMBIAN_ENV" ]] || die "Armbian boot configuration ${ARMBIAN_ENV} is missing"
    local dtbo="${OVERLAY_DIR}/perideck-usb0-host.dtbo"
    safe_parent "$dtbo"
    install -d -m 0755 "$OVERLAY_DIR"
    install -m 0644 "${ARTIFACT_DIR}/perideck-usb0-host.dtbo" "$dtbo"
    backup_file "$ARMBIAN_ENV"
    merge_user_overlays perideck-usb0-host
    write_receipt usb-host "$dtbo"
}

install_nvme_overlays() {
    if (( ! ENABLE_NVME )); then
        log "NVMe overlays disabled (ENABLE_NVME=0); see README.md -> Optional hardware exceptions"
        return 0
    fi

    log "Installing NVMe/PCIe overlays"
    [[ -f "$ARMBIAN_ENV" ]] || die "Armbian boot configuration ${ARMBIAN_ENV} is missing"
    local name
    local -a paths=()
    for name in perideck-pcie-power perideck-pcie-gen2 perideck-pcie-gen1; do
        local dtbo="${OVERLAY_DIR}/${name}.dtbo"
        safe_parent "$dtbo"
        install -m 0644 "${ARTIFACT_DIR}/${name}.dtbo" "$dtbo"
        paths+=("$dtbo")
    done
    backup_file "$ARMBIAN_ENV"
    merge_user_overlays perideck-pcie-power perideck-pcie-gen2
    write_receipt nvme "${paths[@]}"
}

install_audio() {
    log "Installing WirePlumber audio rules and the mixer entry"
    local conf="${SCRIPT_DIR}/assets/wireplumber/70-paddlefish-audio.conf"
    local desktop="${SCRIPT_DIR}/assets/desktop/paddlefish-audio.desktop"
    local system_conf="/etc/wireplumber/wireplumber.conf.d/70-paddlefish-audio.conf"
    local skel_conf="/etc/skel/.config/wireplumber/wireplumber.conf.d/70-paddlefish-audio.conf"
    local app_desktop="/usr/local/share/applications/paddlefish-audio.desktop"

    install -D -m 0644 "$conf" "$system_conf"
    install -D -m 0644 "$conf" "$skel_conf"
    install -D -m 0644 "$desktop" "$app_desktop"

    local -a paths=("$system_conf" "$skel_conf" "$app_desktop")
    if [[ -n "${TARGET_USER}" && -n "${TARGET_HOME}" && -d "${TARGET_HOME}" ]]; then
        local user_conf="${TARGET_HOME}/.config/wireplumber/wireplumber.conf.d/70-paddlefish-audio.conf"
        install -D -m 0644 -o "$TARGET_USER" -g "$TARGET_GROUP" "$conf" "$user_conf"
        paths+=("$user_conf")
    fi
    write_receipt audio "${paths[@]}"
}

install_bluetooth_config() {
    log "Installing the Bluetooth input configuration"
    local conf="/etc/bluetooth/input.conf"
    safe_parent "$conf"
    backup_file "$conf"
    install -D -m 0644 "${SCRIPT_DIR}/assets/bluetooth/input.conf" "$conf"
    systemctl restart bluetooth.service || warn "could not restart Bluetooth; reboot to apply input.conf"
}

install_display_helper() {
    log "Installing the generic USB-C DP readiness helper"
    local bin="/usr/local/bin/paddlefish-display"
    local unit="/etc/systemd/system/paddlefish-display.service"
    safe_parent "$bin"
    safe_parent "$unit"
    install -D -m 0755 "${SCRIPT_DIR}/assets/bin/display.py" "$bin"
    install -D -m 0644 "${SCRIPT_DIR}/assets/systemd/paddlefish-display.service" "$unit"
    systemctl daemon-reload
    systemctl enable paddlefish-display.service
    write_receipt display "$bin" "$unit"
}

install_session_integrations() {
    install_audio
    install_bluetooth_config
    install_display_helper
}

install_hardware() {
    if (( ! HARDWARE_OK )); then
        warn "Skipping kernel-pinned hardware enablement (fan, USB-C host overlay, NVMe)."
        return 0
    fi

    ensure_artifact_dir
    download_artifacts
    install_fan
    install_usb_host_overlay
    install_nvme_overlays
}

final_summary() {
    log "Done"
    local dir mode
    if ((${#PERMISSIVE_DIRS[@]})); then
        for dir in "${!PERMISSIVE_DIRS[@]}"; do
            mode="${PERMISSIVE_DIRS[$dir]}"
            warn "OS-level directory ${dir} is group/world writable (${mode}); installer only validates directories it writes into, continuing"
        done
    fi
    if (( ! HARDWARE_OK )); then
        warn "------------------------------------------------------------"
        warn " KERNEL MISMATCH: kernel-pinned hardware enablement was SKIPPED."
        warn " See README.md -> Kernel mismatch for details and how to proceed."
        warn "------------------------------------------------------------"
    fi
    if (( CONFIG_HASH_DIFFERS )); then
        warn "Config hash differs from Perideck's 26.8.3 build (expected on rolling 26.8.x); hardware was not skipped for this."
    fi
    if (( PIN_KERNEL )); then
        log "PIN_KERNEL=1: ${#PINNED_PACKAGES[@]} kernel/firmware package(s) held; see ${STATE_DIR}/held-packages."
    fi
    (( ENABLE_NVME )) || log "NVMe overlays were not enabled (ENABLE_NVME=0; no NVMe on this board)."
    log "Network configuration was left untouched."
    log "Connect the USB-C monitor before rebooting, then log in on tty1."
    log "Start niri manually with: niri"
    log "Use Super+T for foot, Super+D for fuzzel, Super+E for firefox."
    log "Run wdisplays from fuzzel to arrange monitors (kanshi applies saved profiles automatically)."
    log "Run 'paddlefish-display status' to check USB-C DP readiness."
}

main() {
    [[ $# -eq 0 ]] || {
        printf 'usage: sudo ./install.sh (no options; all choices are baked in)\n' >&2
        exit 2
    }

    require_root
    require_arm64
    require_armbian
    check_platform

    install -d -m 0755 "$STATE_DIR"
    remove_stale_nwg_displays

    TARGET_USER="$(detect_target_user || true)"
    if [[ -n "${TARGET_USER}" ]]; then
        TARGET_HOME="$(getent passwd "$TARGET_USER" | awk -F: '{print $6}')"
        TARGET_GROUP="$(id -gn "$TARGET_USER")"
    else
        TARGET_HOME=""
        TARGET_GROUP=""
    fi

    apt_update
    pin_kernel_packages
    install_runtime_packages
    enable_user_services
    enable_bluetooth
    install_niri
    verify_runtime_dependencies
    validate_config
    install_configs
    install_session_integrations
    install_uhid
    install_hardware
    final_summary
}

main "$@"
