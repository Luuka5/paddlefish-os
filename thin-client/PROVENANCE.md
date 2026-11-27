# Provenance

This directory is a standalone copy. It does not clone, submodule, source or
import the Perideck repository's scripts at runtime. All Perideck scripts and
configuration used here are copied into `assets/`; only two binary artifacts
are fetched as checksum-pinned raw files from a fixed commit.

## Source commits

| Source | Commit | Date | What is used |
| --- | --- | --- | --- |
| Paddlefish `main` | `6a9f6cd7` ("Add ps") | copied 2026-11-17 | the 5 desktop config files |
| Perideck | `7b0f997163f26f87c0d7451225d1f3a03f8ae364` ("Fix publication instructions and document wearing status", 2026-10-29) | pinned 2026-11-27 | copied scripts/configs + pinned raw artifacts |

Nothing is read from the Paddlefish `main` branch at runtime. `COPIED.md` was
replaced by this file; the old "no copying" isolation clause no longer applies
because this merge explicitly copies reviewed material from both sources.

## Pinned runtime downloads

Base URL (pinned commit, never a branch or tag):

```
https://raw.githubusercontent.com/kotXio/Perideck/7b0f997163f26f87c0d7451225d1f3a03f8ae364
```

| Artifact | Path under base URL | SHA-256 | Installed? |
| --- | --- | --- | --- |
| `uhid.ko` | `binaries/uhid/6.6.98-vendor-sun60iw2-arm64/uhid.ko` | `e7783067b8a74d191e9c86acf14d205057075e968084b0d9f9ab3f5eb17aa3c6` | yes, `ENABLE_NVME` independent |
| `perideck-usb0-host.dtbo` | `binaries/usb-host/6.6.98-vendor-sun60iw2/perideck-usb0-host.dtbo` | `e2aedd4da405220d49cf4e5b2b11488ab0393f66f9c9623d10084721b1c739f8` | yes |
| `perideck-pcie-power.dtbo` | `binaries/nvme/6.6.98-vendor-sun60iw2/perideck-pcie-power.dtbo` | `0e7d69a725b06c10a0d32efd24962d03fd410aa5edb520aa4240c592d1bc9cd5` | **no** (`ENABLE_NVME=0`) |
| `perideck-pcie-gen2.dtbo` | `binaries/nvme/6.6.98-vendor-sun60iw2/perideck-pcie-gen2.dtbo` | `ea695a74c405d4cae78c2b9a9492409e48bbde39d63f92613d54eae400f52410` | **no** (`ENABLE_NVME=0`) |
| `perideck-pcie-gen1.dtbo` | `binaries/nvme/6.6.98-vendor-sun60iw2/perideck-pcie-gen1.dtbo` | `595bb21979c9e488ebc34814fa32f0d3b02530b502d4ee8f1797a0ea3cd21448` | **no** (`ENABLE_NVME=0`) |

Copied checksum metadata (verified against `install.sh` constants):
`assets/metadata/uhid.SHA256SUMS`, `assets/metadata/uhid.build.json`,
`assets/metadata/usb-host.SHA256SUMS`, `assets/metadata/nvme.SHA256SUMS`.

`uhid.build.json` records: kernel `6.6.98-vendor-sun60iw2`, vermagic
`6.6.98-vendor-sun60iw2 SMP preempt mod_unload aarch64`, source revision
`2ac08e8c7cdc28abbdc5c9a9dd812f887ae9c79f` of
`orangepi-xunlong/linux-orangepi`, and kernel config SHA-256
`2f703bb73b93c2600cfc62354ed7ce9588821d7d7c201b5dc11ef82f60cfd46f`.
The installer uses `uname -r` and the board model as hard gates; the config
hash is retained **for information only** — Perideck uses it as a
build-reproducibility guard (`integrations/uhid/assets.py:74`), not a
module-loadability test. Rolling 26.8.x legitimately differs. See
[Kernel mismatch](#kernel-mismatch).

Other pinned downloads (unchanged from the original thin client):

| Component | Version | URL | SHA-256 |
| --- | --- | --- | --- |
| niri | `26.04` (`8ed0da44d974c32c6877d2f4630c314da0717ecb`) | `https://github.com/niri-wm/niri/archive/refs/tags/v26.04.tar.gz` | `134c602d8e0d53413a52d6cd58f9ce7e79a07d03288ee0a51ba1abd5db1b1ad9` |
| niri vendored deps | `26.04` | `https://github.com/niri-wm/niri/releases/download/v26.04/niri-26.04-vendored-dependencies.tar.xz` | `407c525cd78710e72455c48741756857ca47dc32910a42f82cd40992a34beed6` |

## Display tools (Debian trixie apt)

`wdisplays` and `kanshi` are installed from the Debian trixie arm64 repository
by `apt-get install --no-install-recommends`, with no upstream source URL,
version pin or SHA-256: APT's own signed repository metadata is the trust
boundary, exactly as for the other runtime packages. Recorded versions at the
time of writing: `wdisplays 1.1.1-1+b2` and `kanshi 1.5.1-2+b1`. `apt upgrade`
may change them; `PIN_KERNEL=1` holds only kernel/firmware packages, not these.

Both use `wlr-output-management-unstable-v1`; niri 26.04 implements version 4.
`wdisplays` is a manual GTK GUI (transient changes), `kanshi` is a hotplug
profile daemon started by `spawn-at-startup "/usr/bin/kanshi"` in the niri
config. `assets/kanshi/config` is an original commented starter (no profiles),
authored for this branch; it is not copied from Paddlefish `main`, whose
`shikane` config uses a different TOML format. Shikane itself is not packaged
in Debian trixie, so it was not used.

Debian trixie ships `wdisplays 1.1.1`, which has a known NULL-head
segmentation fault (`artizirk/wdisplays#18`), fixed upstream in 1.3.0 but not
packaged in trixie. On the single USB-C DP monitor, `niri msg outputs` and
`kanshi` are sufficient; `wdisplays` remains a manual, optional GUI.

The source-built `nwg-displays` 0.5.0 wheel was dropped: its `python3 -m
installer` step (Debian's `python3-installer 0.7.0`) refuses to overwrite
existing files, so a partial earlier install broke re-runs. `install.sh` now
cleans up any leftover `nwg-displays` files instead; `uninstall.sh` does the
same.

## Bluetooth and GTK runtime packages (Debian trixie apt)

`--no-install-recommends` alone used to omit the GTK3 `Recommends:` chain and
the PipeWire BlueZ plugin. These are now installed explicitly from the Debian
trixie arm64 repository (APT's signed metadata is the trust boundary; versions
are not pinned):

| Package | Why |
| --- | --- |
| `librsvg2-common` | SVG gdk-pixbuf loader. Without it GTK cannot load Adwaita's `bullet-symbolic.svg`; `libgtk-3-0t64` only *Recommends* it. |
| `at-spi2-core` | Provides the `org.a11y.Bus` accessibility bus that GTK3 probes; without it every GTK app prints a `dbind-WARNING`. |
| `libgtk-3-bin` | GTK3 helper programs and caches (`libgtk-3-0t64` Recommends). |
| `libspa-0.2-bluetooth` | PipeWire's BlueZ5 SPA plugin; it registers A2DP/HFP endpoints. Without it, connecting Bluetooth headphones fails with `org.bluez.Error.Failed br-connection-profile-unavailable` (it is only a `Recommends` of the `pipewire-audio` metapackage we do not install). |
| `blueman` | GTK Bluetooth manager. The applet is not used because niri has no tray; launch `blueman-manager` from fuzzel. |
| `lxpolkit` | polkit authentication agent, started by `spawn-at-startup` so Blueman's privileged actions can prompt. |
| `mako-notifier` | Wayland notification daemon. It `Provides: notification-daemon`, satisfying Blueman's virtual dependency without pulling an X11-oriented daemon; started by `spawn-at-startup "/usr/bin/mako"`. |

`assets/bluetooth/input.conf` is original to this branch. It pins
`UserspaceHID=true` (the BlueZ 5.73+ default) and `ClassicBondedOnly=true`.
`install.sh` backs up the `bluez` conffile before overwriting it, and
`uninstall.sh` restores it.

## Copied from Paddlefish `main`

| Destination | Source | Status |
| --- | --- | --- |
| `config/niri/config.kdl` | `system_files/all/etc/skel/.config/niri/config.kdl` | Adapted: removed Waybar/nm-applet startup, Waybar toggle, Bluetooth helper binds, swaylock, orca, `playerctl`, `brightnessctl`; kept Srcery colors, navigation/workspace/layout binds, screenshots, Firefox PiP rule, `wpctl` volume keys; replaced the `nwg-displays` `monitor.kdl` include with `spawn-at-startup "/usr/bin/kanshi"`; re-added `spawn-at-startup "/usr/bin/mako"` and `"/usr/bin/lxpolkit"` for notifications and polkit prompts. |
| `config/foot/foot.ini` | `system_files/all/etc/skel/.config/foot/foot.ini` | Adapted: `font=FiraCode:size=9`. |
| `config/fuzzel/fuzzel.ini` | `system_files/all/etc/skel/.config/fuzzel/fuzzel.ini` | Adapted: `font=FiraCode:size=12`. |
| `config/gtk-3.0/settings.ini` | `system_files/all/etc/skel/.config/gtk-3.0/settings.ini` | Verbatim. |
| `config/gtk-4.0/settings.ini` | `system_files/all/etc/skel/.config/gtk-4.0/settings.ini` | Verbatim. |

## Copied / adapted from Perideck

| Destination | Perideck source | License | Status |
| --- | --- | --- | --- |
| `assets/bin/fan_profile.py` | `integrations/fan/fan_profile.py` | Apache-2.0 | Verbatim (lock file `/run/perideck-fan-profile.lock`). |
| `assets/systemd/paddlefish-fan-profile.service` | `integrations/fan/perideck-fan-profile.service` | Apache-2.0 | Adapted: description + script path. |
| `assets/modules-load.d/paddlefish-uhid.conf` | `integrations/uhid/install.py` autoload content | Apache-2.0 | Adapted wording. |
| `assets/wireplumber/70-paddlefish-audio.conf` | `integrations/audio/70-perideck-xreal.conf` | Apache-2.0 | Verbatim rules + comment that it is inert on a generic monitor. |
| `assets/desktop/paddlefish-audio.desktop` | `integrations/audio/perideck-audio.desktop` | Apache-2.0 | Adapted name. |
| `assets/dts/perideck-usb0-host.dts` | `integrations/usb-host/perideck-usb0-host.dts` | Apache-2.0 | Verbatim. |
| `assets/dts/perideck-pcie-{power,gen1,gen2}.dts` | `integrations/nvme/*.dts` | Apache-2.0 | Verbatim, reference only (`ENABLE_NVME=0`). |
| `assets/bin/display.py` | `integrations/xreal/lib/controller.py`, `core.py` | Apache-2.0 AND MIT | New generic port: Type-C DP readiness, generic EDID validation, one bounded `detect`/`on` reprobe. XREAL identity/modes, xrandr, `modetest` DE-0, power-reset, Xorg session removed. |
| `assets/metadata/*` | `binaries/*/SHA256SUMS`, `build.json` | Apache-2.0 / GPL-2.0 module metadata | Verbatim. |
| `install.sh`, `uninstall.sh` safety helpers | `integrations/managed_files.py`, installers | Apache-2.0 (patterns, adapted) | Reimplemented in bash: receipts (sha256+mode), timestamped boot-config backups, `sha256sum` gates, `dpkg -S` removal guards, hardened units. `safe_parent()` is **adapted**, not verbatim: Perideck's `safe()` (`integrations/managed_files.py:23-29`) requires `root:root` and no `0o022` bits on every ancestor to `/`; here the walk stops before OS-managed top-level dirs, refuses symlinks and world-writable (`0o002`) ancestors, applies strict `0o022` only to the nearest existing parent, and only warns on a permissive top-level dir. Reason: the target Armbian trixie board has `/usr` at `775 root:root` (group `root` has no members) and requires merged-usr symlinks (`/lib -> usr/lib`, `/bin`, `/sbin`), which the verbatim guard would refuse. |
| `README.md` sections | Perideck `README.md`, `docs/*.md`, integration READMEs | CC BY 4.0 | Summarised/adapted with attribution in `NOTICE`. |

`LICENSES/` contains the Apache-2.0, CC-BY-4.0, MIT-Aric-Showalter and
GPL-2.0 texts. `NOTICE` records the third-party attributions. The downloaded
`uhid.ko` is **GPL-2.0-or-later** (David Herrmann and Linux contributors),
compiled by Perideck with only debug data stripped; it is not Apache-2.0.

## What was dropped

Xorg/Xfce/glamor/GLX/XPresent, `xrandr` mode-setting, `startx`/tty2
reservation, `modetest` DE-0 bootstrap, XREAL 1S native-mode table and USB
power-reset, wpa_gui, Netplan/wpa_supplicant network changes,
greetd autologin, PowerVR, Chromium/Cedar hardware video, AirPlay, Xfce
panel/genmon/telemetry, and the source-built `nwg-displays` 0.5.0 wheel
(replaced by the Debian `wdisplays` + `kanshi` packages; see
[Display tools](#display-tools-debian-trixie-apt)). These conflict with the
required Wayland/niri + Firefox + fuzzel desktop, are not applicable to a
generic USB-C DP monitor, or were dropped to remove an idempotency failure.

## Kernel mismatch

Perideck pins Armbian 26.8.3 / `6.6.98-vendor-sun60iw2` with a specific kernel
config. This branch targets rolling 26.8.x, so the version string can match
while the config differs.

- **Hard gates** (`uname -r`, board model): a mismatch prints a loud
  `KERNEL MISMATCH` block and, with `STRICT_KERNEL_CHECK=1`, skips all
  kernel-pinned hardware enablement while still installing the base desktop.
  `STRICT_KERNEL_CHECK=0` warns but continues. No mismatched module is
  force-loaded.
- **Config hash** (`/boot/config-$(uname -r)` vs `2f703bb7…`): a difference is
  printed as a non-blocking `CONFIG HASH DIFFERS` warning and does **not** skip
  hardware. It is information only; the authoritative ABI checks are
  `modinfo -F vermagic`, `modinfo -n`, `depmod`, `modprobe -n` and `modprobe`
  in `install_uhid()`.

## Kernel pinning

`PIN_KERNEL=0` is baked into `install.sh` and leaves apt state untouched. With
`PIN_KERNEL=1` the installer discovers installed kernel/firmware packages via
`dpkg-query`, `apt-mark hold`s them, verifies with `apt-mark showhold` and
records the list in `/var/lib/paddlefish-thin-client/held-packages`. The
equivalent manual commands (`armbian-config --cmd UPD002`, `apt-mark hold`,
`UNAT03`, `UPD001`) are documented in README.md. Neither installer nor
`uninstall.sh` unholds packages. A kernel upgrade would strand `uhid.ko` in
the old `/lib/modules/<kernel>/` tree, break the exact-kernel check in
`fan_profile.py`, and may invalidate the DT overlays — hence the pin.

## Optional hardware exceptions

No NVMe drive is installed on this board: `ENABLE_NVME=0` keeps the NVMe DTS
sources and checksum metadata in the repo but skips all downloads, installs,
`user_overlays` entries and fstab changes. Set `ENABLE_NVME=1` after attaching
the adapter to enable it. The WirePlumber audio rule is inert on a generic USB-C
DP monitor but kept for future XREAL use.

## Phase 2 reminder

After the base is confirmed working on the board: evaluate PowerVR for niri
(GPL v2 `pvrsrvkm.ko` + firmware/EGL/GLES/Vulkan libs, GBM/EGL validation,
removal of Perideck's Xorg coupling), then Cedar hardware video (Chromium
preferred, or a Firefox rewrite). Both keep the exact-kernel pin risk.

## Review checklist for future copies

1. Copy the upstream file into this directory; never reference it in place.
2. Re-apply the adaptations listed above and keep SPDX headers.
3. Update the pinned commit, URLs and SHA-256 values here and in `install.sh`.
4. Run `bash -n install.sh uninstall.sh`, `shellcheck` if available,
   `python3 -m py_compile assets/bin/*.py`, and `niri validate --config
   config/niri/config.kdl`.
5. Keep the Paddlefish `main` branch and its CI untouched.
