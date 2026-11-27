# Paddlefish thin client

A one-shot installer that turns an Orange Pi Zero 3W into a thin client:
Armbian boots to a minimal CLI login, `niri` is started manually on tty1, and
the real development work happens over SSH on a separate host running the
published Paddlefish dev images.

This directory is a standalone, self-contained copy. It does not clone,
submodule, source or import the Perideck repository's scripts: all Perideck
scripts and configuration used here are copied into `assets/` and recorded in
`PROVENANCE.md`. The only runtime contact with Perideck is a checksum-pinned raw
download of two binary artifacts (`uhid.ko`, `perideck-usb0-host.dtbo`) from a
fixed commit; see `PROVENANCE.md` for the exact URLs and SHA-256 values. Nothing
is read from the `main` branch of this repository at runtime.

## Target hardware

- Orange Pi Zero 3W, 12 GB LPDDR5 variant
- Allwinner A733 (`sun60iw2`), 2× Cortex-A76 + 6× Cortex-A55
- Wi-Fi 6 and Bluetooth 5.4; no Ethernet and no USB-A ports
- One mini HDMI 2.0 output
- One USB-C 3.1 Gen 2 OTG port with DisplayPort Alt Mode
- One separate USB-C power-only port, 5 V/3 A, no USB-PD
- **No NVMe drive is installed on this board** (see [Optional hardware
  exceptions](#optional-hardware-exceptions))
- Generic USB-C DisplayPort monitor, not XREAL glasses

Use a USB-C hub or a Bluetooth keyboard and mouse. The board cannot be powered
from the monitor's USB-C port.

## Image and USB-C display

Use **Armbian 26.8.x Rolling Release, Debian 13 (trixie), Minimal/IOT CLI,
vendor kernel 6.6.98**. All published Zero 3W images are minimal CLI images
with the vendor kernel; there is no mainline-kernel or desktop image for this
board. Debian is preferred over Ubuntu here because Debian's Firefox ESR is a
real `.deb`, while Ubuntu's `firefox` is a snap transitional package.

USB-C display notes:

- Native USB-C DisplayPort monitors use the 4-lane DP-only mode
  (`TYPEC_DP_STATE_C`). The vendor kernel generally handles this.
- USB-C DP+USB adapters, docks, and touch monitors use 2-lane DP and need
  Armbian PR #11211 (merged 2026-11-04). Stable 26.8.1 and 26.8.3 predate that
  fix; the current rolling image is built after it.
- The upstream HPD-before-PHY issue is still open. Connect the monitor
  **before** booting the board. `paddlefish-display.service` and the
  `paddlefish-display` CLI help with the empty-EDID case.
- Mini HDMI is the fallback output for debugging.
- Use a separate 5 V/3 A supply for the board's power-only USB-C port.

## Kernel mismatch (read this before installing)

Perideck's prebuilt `uhid.ko`, device-tree overlays and fan profile target
**Armbian 26.8.3** with kernel **`6.6.98-vendor-sun60iw2`** and a specific
kernel config (SHA-256
`2f703bb73b93c2600cfc62354ed7ce9588821d7d7c201b5dc11ef82f60cfd46f`). This
branch targets the **rolling 26.8.x** image, so the version string can match
while the build/config differs. The two checks are treated differently:

- **Hard gates**: `uname -r` must equal `6.6.98-vendor-sun60iw2` and the board
  model must be `Orange Pi Zero 3W`. A hard mismatch prints a loud
  `KERNEL MISMATCH` block and, with `STRICT_KERNEL_CHECK=1`, **skips the
  kernel-pinned hardware enablement** (fan profile, USB-C host overlay, NVMe
  overlays if enabled). The niri/foot/fuzzel/firefox base install still
  completes and the warning is repeated in the final summary. UHID is handled
  separately: if the running kernel already provides `uhid` it is used and
  `paddlefish-uhid.conf` is installed so it loads at boot; only when no module
  exists is the pinned Perideck `uhid.ko` needed, and then the `modinfo`
  vermagic check and `modprobe -n` plan check remain authoritative. No
  mismatched module is ever force-loaded. Set `STRICT_KERNEL_CHECK=0` to allow
  the pinned module anyway.
- **Informational only**: `/boot/config-$(uname -r)` is compared with
  Perideck's pinned 26.8.3 config hash. A difference is **expected on rolling
  26.8.x** and prints a non-blocking `CONFIG HASH DIFFERS` warning; it does
  **not** skip hardware. That hash is Perideck's build-reproducibility guard
  (`integrations/uhid/assets.py:74`), not a module-loadability test. The real
  ABI checks happen in `install_uhid()`: vermagic, `modinfo -n`, `depmod`,
  `modprobe -n` and an actual `modprobe`.

If the kernel is ever upgraded, see [Keeping the pinned kernel](#keeping-the-pinned-kernel).

## Keeping the pinned kernel

A kernel upgrade (via `apt upgrade`, `armbian-upgrade` or unattended-upgrades)
installs newer `linux-image-*`, `linux-dtb-*`, `linux-u-boot-*` and
`armbian-firmware` packages. Perideck warns about exactly this
(`README.md:202-207`, `docs/installation.md:36-39`). On an upgrade:

- `uname -r` changes, so the hard gate mismatches and hardware is skipped.
- The installed `uhid.ko` lives in `/lib/modules/<old>/updates/paddlefish/`;
  the new kernel's module tree will not contain it, so BLE mice stop working.
- `fan_profile.py` requires `platform.release() ==
  6.6.98-vendor-sun60iw2`, so the fan service fails.
- `/boot/overlay-user/*.dtbo` were compiled against the old base DTB, so
  U-Boot may reject them at boot.
- Unaffected: niri, foot, fuzzel, firefox, the audio rule, the DP helper and
  all copied configs. `uninstall.sh` derives the module's kernel from its
  receipt, so cleanup still works after a drift.

### Pin it manually (no reinstall)

```sh
sudo armbian-config --cmd UPD002      # Disable Armbian firmware upgrades
                                      # (holds kernel + u-boot + firmware)
sudo apt-mark showhold                # verify
```

Or, more directly (armbian-config's freeze has a known naming-scheme bug):

```sh
dpkg -S /boot/config-$(uname -r)      # discover the owning kernel package
sudo apt-mark hold linux-image-vendor-sun60iw2 linux-dtb-vendor-sun60iw2 \
                    linux-headers-vendor-sun60iw2 armbian-firmware
sudo apt-mark showhold
sudo armbian-config --cmd UNAT03      # optional: disable unattended upgrades
```

Holds are respected by `armbian-upgrade`. `UPD001` re-enables firmware
upgrades; `apt-mark unhold <pkg>` undoes individual holds.

Verify:

```sh
apt list --upgradable | grep -Ei 'linux-|armbian-firmware|u-boot'
apt-mark showhold
uname -r
sha256sum /boot/config-$(uname -r)
```

There should be no upgradable kernel packages, and `uname -r` should stay
`6.6.98-vendor-sun60iw2` after a reboot. **Tradeoff**: freezing blocks kernel
security updates, so only do this on a trusted network.

### In the installer (optional)

`PIN_KERNEL=0` is baked into `install.sh` and leaves apt state untouched. Set
`PIN_KERNEL=1` to have the one-shot discover the installed kernel/firmware
packages with `dpkg-query`, `apt-mark hold` them, verify with
`apt-mark showhold`, and record the list in
`/var/lib/paddlefish-thin-client/held-packages`. Neither installer nor
`uninstall.sh` ever unholds them.

### If the kernel was already upgraded

Run `sudo ./uninstall.sh` (receipts still remove the old module by absolute
path), then boot the supported kernel again (select it in the boot menu, or
restore from a backup) and re-run `install.sh`. Alternatively rebuild
the artifacts for the new kernel: `uhid.ko` needs Perideck's
`integrations/uhid/build.py` with matching `linux-headers-vendor-sun60iw2`,
GCC 14, `Module.symvers` and `autoconf.h`; the DT overlays may need
recompiling against the new base DTB. New artifacts also mean new SHA-256
constants in `install.sh` and `PROVENANCE.md`.

## Flash and first boot

1. Flash the Armbian Minimal CLI image for the Orange Pi Zero 3W.
2. Boot with the USB-C monitor already connected.
3. Log in on tty1 and connect Wi-Fi with `sudo nmtui`.
4. Copy this directory to the board, for example:
   `scp -r thin-client user@thin-client.local:~/`
5. Run the installer locally on tty1:
   `cd ~/thin-client && sudo ./install.sh`
6. Reboot, connect the monitor before power, and log in on tty1 again.
7. Start niri manually with `niri`.

`install.sh` takes **no command-line options**; every choice is baked in as a
constant at the top of the script. The first run downloads and builds niri on
the board. Expect roughly 15–40 minutes depending on storage and network speed,
and keep several GB free. Running the installer again is safe and skips the
niri build if it already succeeded.

The installer does not edit Netplan, reconfigure `systemd-networkd`, or invoke
`systemctl` for NetworkManager. Existing network configuration is left alone.

## What the installer does

From the paddlefish thin-client branch:

- Installs a minimal Wayland desktop package set from Debian trixie apt:
  `foot`, `fuzzel`, `firefox-esr`, `wdisplays`, `kanshi`,
  PipeWire/WirePlumber, `pavucontrol`, NetworkManager, fonts, portals, OpenSSH
  client, and the Mesa/XCB runtime libraries niri loads.
- Keeps NetworkManager available for `nmtui` and `nmcli`, but does not invoke
  `systemctl` or Netplan to start, enable, disable, or reconfigure networking.
- Builds niri v26.04 from pinned source and pinned vendored dependencies,
  verifying both SHA-256 checksums. The build embeds the pinned commit.
- Removes leftover `nwg-displays` files from earlier installs under
  `/usr/local` (globs guarded by `dpkg -S`), so a partial previous install
  cannot break a re-run.
- Verifies niri's runtime libraries with `ldconfig`/`ldd` and reports the
  Debian package that provides any missing library.
- Installs niri directly from the built artifacts, without `cargo-deb` and
  without pulling the unused `alacritty` dependency.
- Installs the copied niri, foot, fuzzel, GTK and kanshi configuration into
  `/etc/skel` and the current human user's home directory. The kanshi starter
  config is only created when missing, so user profiles survive re-runs.
- Enables PipeWire, PipeWire-Pulse, and WirePlumber user units globally.
- Creates `~/Pictures/Screenshots` for the screenshot bind.

Copied/adapted from Perideck:

- **Fan profile**: a hardened oneshot service that lowers the CPU fan trip from
  55 °C to 50 °C. The kernel keeps PWM and thermal protection.
- **UHID support**: the running kernel's own `uhid` module when present, or a
  checksum-pinned `uhid.ko` otherwise, plus a `modules-load.d` autoload so
  BlueZ can expose paired Bluetooth HID devices (BLE mice/keyboards and
  media-button headsets). The autoload file is always installed; the pinned
  module is only written when the kernel matches and no UHID implementation
  exists.
- **USB-C power-port host overlay**: `perideck-usb0-host.dtbo` in
  `/boot/overlay-user`, merged into a single `user_overlays=` line in
  `/boot/armbianEnv.txt` with a timestamped backup.
- **WirePlumber USB-audio rule + mixer entry**: prefers the XREAL 1S USB
  speakers/microphone by USB identity. On a generic USB-C DP monitor this rule
  is inert.
- **Generic USB-C DP readiness helper**: `paddlefish-display` (status/rescan/
  wait) and its boot-time oneshot service. It waits for Type-C DP HPD, validates
  the generic EDID and performs one bounded `detect`/`on` reprobe per boot when
  the EDID is empty. It never sets modes: niri picks the mode from the EDID.
- **Safety patterns**: SHA-256 gates on every downloaded artifact, per-feature
  receipts (sha256 + mode) in `/var/lib/paddlefish-thin-client`, symlink and
  root-ownership guards on system paths, timestamped backups of
  `armbianEnv.txt`, hardened systemd units and `dpkg -S` checks on uninstall.
- **Kernel pinning (optional)**: with `PIN_KERNEL=1`, discovers the installed
  kernel/firmware packages with `dpkg-query` and `apt-mark hold`s them. Default
  `0` leaves apt state untouched. See
  [Keeping the pinned kernel](#keeping-the-pinned-kernel).

There is no greetd, no autologin, no display manager, no auto-launch hook, no
Waybar, no notification daemon, no screen locker, no Fish configuration, and no
Neovim configuration. Login stays manual on tty1; run `niri` when ready.

## Baked-in constants and optional hardware exceptions

All choices live at the top of `install.sh`. No flags are accepted.

| Constant | Value | Meaning |
| --- | --- | --- |
| `PERIDECK_COMMIT` | `7b0f997163f26f87c0d7451225d1f3a03f8ae364` | pinned raw-download commit |
| `KERNEL` | `6.6.98-vendor-sun60iw2` | exact kernel for hardware enablement |
| `STRICT_KERNEL_CHECK` | `1` | warn + skip kernel-pinned HW on a hard kernel mismatch |
| `PIN_KERNEL` | `0` | `1` = apt-mark hold kernel/firmware packages |
| `ENABLE_NVME` | `0` | no NVMe on this board |

### Optional hardware exceptions

- **NVMe / PCIe**: there is no NVMe drive on this board. The three DTS sources
  and their `SHA256SUMS` are copied into `assets/dts/` and `assets/metadata/`
  for provenance, but with `ENABLE_NVME=0` the installer does **not** download
  the `.dtbo` files, does **not** install them into `/boot/overlay-user`, does
  **not** add `perideck-pcie-*` to `user_overlays=`, and does **not** touch
  `/etc/fstab`. To enable later: attach a Waveshare PCIe TO M.2 MINI (SKU
  27580), set `ENABLE_NVME=1`, re-run `install.sh`, reboot, then add a
  `nofail` ext4 mount for the SSD's UUID to `/etc/fstab` and verify with
  `findmnt --verify`. Gen1 is provided as a fallback overlay; only power+Gen2
  are enabled by default.
- **Kernel mismatch**: `uname -r` / board mismatches warn loudly and skip
  kernel-pinned hardware; a config-hash difference is a non-blocking warning.
  See [Kernel mismatch](#kernel-mismatch-read-this-before-installing) and
  [Keeping the pinned kernel](#keeping-the-pinned-kernel).
- **Kernel pinning**: `PIN_KERNEL=0` leaves apt state untouched; see
  [Keeping the pinned kernel](#keeping-the-pinned-kernel).
- **XREAL-specific features** (native 21:9/32:9/16:18 modes, USB VBUS
  power-reset, XREAL session JSON) are intentionally not ported because the
  target display is a generic USB-C DP monitor.

## Using the session

After login on tty1, start niri manually:

```sh
niri
```

Use `niri-session` instead if you want niri to run through the installed
systemd user units.

- `Super+T` or `Super+Return`: open foot
- `Super+D` or `Super+Space`: open fuzzel
- `Super+E`: open Firefox
- `Mod+Shift+/`: show the niri hotkey overlay

Wi-Fi and other network setup: run `nmtui` inside foot. Bluetooth: use
`blueman-manager` from fuzzel, or `bluetoothctl` inside foot; for a new device
run `power on`, `agent on`, `default-agent`, `scan on`, then `pair`, `trust`
and `connect` (a bare `connect` on an unpaired or untrusted device fails with
`br-connection-profile-unavailable`). `mako` is started for desktop
notifications and `lxpolkit` for privileged prompts. Audio: run `pavucontrol`,
or use the volume keys managed by WirePlumber (already bound in the niri
config). The `Paddlefish Audio` desktop entry is available from fuzzel.

To arrange monitors, run `wdisplays` from fuzzel or foot. It uses niri's
`wlr-output-management-unstable-v1` support (version 4 in niri 26.04); changes
are transient and are not written into `config.kdl`. `kanshi` is started by
`spawn-at-startup` in the niri config and re-applies profiles automatically at
startup and on hotplug. Its config is `~/.config/kanshi/config` — the shipped
starter has no active profiles, so it changes nothing until you add one. Find
output names with `niri msg outputs`. Run these tools inside niri, not over SSH
or from a bare tty. With the single USB-C DP monitor this is optional: niri
already picks the mode from the EDID.

There is no `monitor.kdl` include and no `nwg-displays` profile directory.

Display readiness:

```sh
paddlefish-display status
sudo paddlefish-display rescan
```

`status` prints Type-C DP HPD state, DRM connector status, EDID validity and
the EDID's preferred mode. `rescan` performs the single bounded `detect`/`on`
reprobe (run it before starting niri; it refuses to touch DRM while a
compositor holds `/dev/dri/card0`). `paddlefish-display.service` runs `wait`
once at boot and never fails the boot.

## Verifying the install

```sh
niri --version
niri validate --config ~/.config/niri/config.kdl
ldd /usr/bin/niri | grep 'not found'
command -v wdisplays kanshi
dpkg-query -W -f='${Package} ${Version}\n' wdisplays kanshi
dpkg-query -W -f='${Package} ${Version}\n' librsvg2-common at-spi2-core libspa-0.2-bluetooth blueman mako-notifier
cat /etc/bluetooth/input.conf
wpctl status | grep -i blue
pgrep -a kanshi
ls /usr/local/bin/*displays* 2>/dev/null || true
grep -F 'e7783067b8a74d191e9c86acf14d205057075e968084b0d9f9ab3f5eb17aa3c6' assets/metadata/uhid.SHA256SUMS
systemctl status paddlefish-fan-profile.service
cat /sys/class/thermal/thermal_zone*/trip_point_0_temp
modinfo -n uhid
modinfo -F vermagic /lib/modules/$(uname -r)/updates/paddlefish/uhid.ko
modprobe -n -b -v uhid
lsmod | grep uhid
cat /boot/armbianEnv.txt
paddlefish-display status
niri msg outputs
apt-mark showhold
apt list --upgradable | grep -Ei 'linux-|armbian-firmware|u-boot'
```

A `CONFIG HASH DIFFERS` warning is expected on rolling 26.8.x and does not
block hardware; confirm the module ABI with `modinfo -F vermagic` and
`modprobe -n -b -v uhid`. A `KERNEL MISMATCH` warning means `uname -r` (or the
board) differs — check `uname -r` before changing `STRICT_KERNEL_CHECK`.
Kernel/firmware holds are listed by `apt-mark showhold`; see
[Keeping the pinned kernel](#keeping-the-pinned-kernel).

## Troubleshooting

USB-C display not detected:

```sh
dmesg | grep -Ei 'typec|edp|dp'
for f in /sys/class/drm/card*-*/status; do printf '%s: ' "$f"; cat "$f"; done
niri msg outputs
paddlefish-display status
sudo paddlefish-display rescan
```

Connect the monitor before powering the board, confirm the board has its own
5 V/3 A supply, and try mini HDMI to separate a display problem from a DP
problem.

niri did not start after login:

```sh
tty
id -u
niri --version
niri validate --config ~/.config/niri/config.kdl
journalctl --user -u niri -b
ldd /usr/bin/niri | grep 'not found'
```

If niri panics while loading LibEGL with `libxcb-dri2.so.0`, install the
missing provider (`sudo apt-get install libxcb-dri2-0`). Run `niri` from a
text console as the regular user. Do not use `su` to start it. X11
applications are not supported because XWayland is not installed.

No audio:

```sh
systemctl --user status pipewire pipewire-pulse wireplumber
wpctl status
pavucontrol
```

Bluetooth LE mouse pairs but does not move: confirm `/dev/uhid` exists,
`lsmod | grep uhid` shows it loaded, and
`/etc/modules-load.d/paddlefish-uhid.conf` is present; reconnect the mouse. The
autoload file is installed even when the distro kernel already provides `uhid`;
the pinned module is only used when no `uhid` exists. A `CONFIG HASH DIFFERS`
warning does not skip UHID; if `KERNEL MISMATCH` was printed, see
[Kernel mismatch](#kernel-mismatch-read-this-before-installing).

Bluetooth headphones/speakers fail with
`br-connection-profile-unavailable`: the audio profile is not registered.
Confirm `libspa-0.2-bluetooth` is installed, then reboot (or restart
`pipewire`, `pipewire-pulse` and `wireplumber` as the user) so WirePlumber
exposes A2DP/HFP, and reconnect. If the device has media buttons, also check
`/dev/uhid` and `/etc/bluetooth/input.conf` (`UserspaceHID=true`, the `bluez`
default on trixie).

Fan profile did not apply: check `systemctl status paddlefish-fan-profile` and
`journalctl -u paddlefish-fan-profile -b`. The service waits up to 25 s for the
thermal zones and refuses unexpected device-tree fan settings.

Overlays did not apply: confirm a single `user_overlays=` line in
`/boot/armbianEnv.txt`, that `/boot/overlay-user/*.dtbo` exist, and that you
rebooted after installing. A timestamped
`/boot/armbianEnv.txt.before-paddlefish-*` backup is kept.

`wdisplays` prints AT-SPI/dbind or Adwaita pixbuf warnings, or exits with
`Muistialueen ylitys` (SIGSEGV): the warnings mean `at-spi2-core` or
`librsvg2-common` is missing and are fixed by this installer. The Debian
trixie `wdisplays 1.1.1` also has a known NULL-head segfault
(`artizirk/wdisplays#18`, fixed upstream in 1.3.0, not packaged in trixie);
with the single USB-C DP monitor, arranging outputs is optional — use
`niri msg outputs` and `kanshi`. `wdisplays` needs a compositor implementing
`wlr-output-management-unstable-v1` (niri 26.04 supports version 4); run it
inside niri, not over SSH.

`kanshi` changes nothing: the shipped `~/.config/kanshi/config` is a commented
starter with no profiles, which is intentional. Add a `profile { ... }` block
and either restart the niri session or run `pkill kanshi; kanshi &`. Check the
niri session log if the `spawn-at-startup "/usr/bin/kanshi"` line failed to
launch it.

## Uninstall

The uninstall script removes installed files by default, including leftover
`nwg-displays` files from earlier installs under `/usr/local`, the
Perideck-derived files tracked by receipts, and the overlay names from
`user_overlays=`. It keeps packages and user configuration unless asked
otherwise.

```sh
sudo ./uninstall.sh --dry-run
sudo ./uninstall.sh
sudo ./uninstall.sh --purge-configs
sudo ./uninstall.sh --clean-temp
sudo ./uninstall.sh --list-packages
```

`--purge-configs` removes the copied niri, foot, fuzzel, GTK, WirePlumber and
kanshi configuration from `/etc/skel` and the selected user's home.
`--list-packages` only prints review hints; package removal is intentionally
manual. APT holds created with
`PIN_KERNEL=1` are **not** undone by the uninstaller — use `apt-mark unhold`
or `sudo armbian-config --cmd UPD001` yourself.

## Provenance and licensing

See `PROVENANCE.md` for the exact source commits, artifact URLs, SHA-256
values, what was adapted and what was dropped. `NOTICE` and `LICENSES/` carry
the third-party attributions and license texts (Apache-2.0, CC BY 4.0, MIT,
GPL-2.0). Documentation derived from Perideck is CC BY 4.0.

## Phase 2 (deferred, reminder)

PowerVR GPU acceleration and Cedar hardware video decoding were deliberately
skipped for this first, working base. **After the base is confirmed working on
the board**: revisit (a) PowerVR for niri — vendor `pvrsrvkm.ko` + firmware/
EGL/GLES/Vulkan libs from pinned URLs, validate `EGL_PLATFORM_GBM_KHR`/GBM
under niri, and replace Perideck's Xorg GLX-disabled/glamor/XPresent/xrandr/
`modetest` coupling; then (b) Cedar hardware video — prefer Chromium (Perideck's
ready-made VA driver/worker/CDP/MV3 stack still needs a Wayland port) or the
larger Firefox rewrite. Both depend on (a) and keep the exact-kernel pin risk.
