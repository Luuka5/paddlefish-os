# Paddlefish OS

Clean, immutable bootc container images for a personal OS. The repo only
builds container images; it ships no installer or install media.

## Images

| Variant | Base | Notes |
|---------|------|-------|
| `desktop` | `ghcr.io/ublue-os/base-main:latest` | graphical desktop (no NVIDIA) |
| `desktop-nvidia` | `ghcr.io/ublue-os/base-main:latest` | graphical desktop, NVIDIA drivers |
| `server` | `quay.io/fedora/fedora-bootc:45` | headless, minimal tools |

## Build

```sh
./scripts/build.sh desktop        # or: desktop-nvidia | server | all
```

Produces `localhost/paddlefish-os-<variant>:latest`. Push it to a registry to
install it. Pinned base and akmods image versions live in
`scripts/versions.env`; update the desktop base and NVIDIA akmods pins together.

## Install

The images bake **no** default user; create your own account. There are two
ways to install.

### Fresh install (`bootc install`)

From any Linux environment with podman (for example a Fedora live USB), install
onto a whole disk:

```sh
sudo podman run --rm --privileged --pid=host --ipc=host \
    -v /var/lib/containers:/var/lib/containers \
    -v /dev:/dev \
    ghcr.io/luuka5/paddlefish-os-<variant>:latest \
    bootc install to-disk --wipe \
    --target-imgref ghcr.io/luuka5/paddlefish-os-<variant>:latest /dev/sdX
```

`/dev/sdX` is erased and replaced. On first boot the system prompts for a
username and either a password or an SSH public key. A password enables console
login and password-based `sudo`; without one, the account uses the SSH key and
passwordless `sudo`.

For headless installs that need SSH before firstboot, bind-mount a key and add
`--root-ssh-authorized-keys`:

```sh
sudo podman run --rm --privileged --pid=host --ipc=host \
    -v /var/lib/containers:/var/lib/containers \
    -v /dev:/dev \
    -v "$PWD/authorized_keys:/run/authorized_keys:ro" \
    ghcr.io/luuka5/paddlefish-os-<variant>:latest \
    bootc install to-disk --wipe \
    --root-ssh-authorized-keys /run/authorized_keys \
    --target-imgref ghcr.io/luuka5/paddlefish-os-<variant>:latest /dev/sdX
```

The flag is root-only and does not create the normal user.

The `server` variant runs `sshd` with key-only authentication. Provide an SSH
key during firstboot or provisioning; a password-only account is console-only.

### Switch an existing bootc system (`bootc switch`)

Install any Fedora bootc-based system with its official installer, creating
your user account, then:

```sh
sudo bootc switch ghcr.io/luuka5/paddlefish-os-<variant>:latest
```

`bootc switch` preserves `/etc` and `/var`, so the user account and its home
directory survive the switch.

After install, the system tracks the image it was installed from or switched
to; update it with `sudo bootc upgrade`.

## User config

Default user configuration ships in `/etc/skel` (shell, terminal, compositor,
editor defaults) and is applied when a new account is created. Accounts created
**after** installing get the defaults automatically. If your account already
exists, apply them to your home once:

```sh
cp -r /etc/skel/. ~/
```

New accounts use the shell configured as the image default.

## Desktop

The desktop variants ship PipeWire (audio, `pavucontrol`) plus the gnome
portal backend, so screen sharing and portal-based screenshots work out of the
box. The PipeWire, mako, and shikane user units are enabled automatically on
first login.

The Warehouse Flatpak is installed on first boot via `flatpak preinstall`.
That boot needs network once; if it was offline, run
`sudo systemctl start paddlefish-flatpak-preinstall` afterwards.

### Clipboard

Neovim uses a native clipboard provider when a display is available
(`wl-clipboard` on Wayland, `xclip`/`xsel` on X11), so the `+`/`*` registers
work normally. Where there is no display — an SSH session or a headless
container — it falls back to OSC 52 **copy-only**: yanks still reach the host
clipboard, but programs can never read it. Paste with the terminal's own
binding (`Ctrl+Shift+V` in foot); this is enforced by `[security]
osc52=copy-enabled` in `foot.ini`, so no application can read the clipboard
without a keypress. See `system_files/all/usr/share/paddlefish/nvim/clipboard.lua`.

## Development containers

Separate development container images live alongside the OS images. They are
run on demand, one instance per project directory, and are not part of the
installed OS. Basic tooling (fish, zoxide, vim, git, ripgrep, fd, fzf,
wl-clipboard, tailscale, podman client) is unified with the server image via
`scripts/base.sh`; the language toolchains and agents are dev-only.

| Variant | Purpose |
|---------|---------|
| `paddlefish-dev-core` | CLI toolchains and agents, no GUI/GPU stack |
| `paddlefish-dev-gui` | core plus mesa/radv/anv/lavapipe for AMD/Intel/software GPUs |
| `paddlefish-dev-nvidia` | gui plus NVIDIA CDI glue and the CUDA toolkit (driver libs come from the host) |

Each image includes: Node.js + npm + pnpm + bun + TypeScript + Tailwind CLI,
Rust via rustup (with clang + mold and the Bevy Linux build deps), Go + gopls,
a C/C++ toolchain (gcc, clang, clangd, cmake, ninja, gdb/lldb), OpenSSH server
and client, and pinned `opencode` and `pi` coding agents plus the Paseo
CLI/daemon. The nvidia variant
adds `cuda-toolkit`. Rust toolchains use rustup with `stable` preinstalled under
`/usr/local/rustup`; that directory is writable by `dev`, so project-pinned or
additional toolchains such as `nightly` can be installed at runtime with
`rustup`, but runtime-installed toolchains live in the container filesystem and
are removed by `--clean` or recreating the container. Paseo is only installed;
starting it and exposing its daemon or web UI is left to the user. The Neovim
config is fuller than the base OS: it bootstraps lazy.nvim and Mason and
installs LSP servers, and uses the `habamax` colorscheme with true color (the
base OS keeps the terminal's srcery palette). All config is baked into the
image's `/home/dev`; there is no per-project home volume and no seeding.

### Run

```sh
./scripts/paddlefish-dev                     # core, fish shell in /workspace
./scripts/paddlefish-dev --local             # build from source instead of pulling
./scripts/paddlefish-dev --gui               # share the Wayland/X11 session
./scripts/paddlefish-dev --gpu=amd           # AMD/Intel GPU via /dev/dri
./scripts/paddlefish-dev --gpu=nvidia        # NVIDIA via CDI
./scripts/paddlefish-dev -p 3000:3000        # publish a port (repeatable)
./scripts/paddlefish-dev --net=host          # host networking (no -p)
./scripts/paddlefish-dev --podman            # podman-in-podman sidecar
./scripts/paddlefish-dev --mount-vcs-config  # share host jj/git config read-only
./scripts/paddlefish-dev -- cargo test       # run a command instead of a shell
./scripts/paddlefish-dev --profile=gpu=nvidia+podman  # reuse a saved kind
./scripts/paddlefish-dev --keep              # leave container running after exit
./scripts/paddlefish-dev --clean             # remove this project's container
./scripts/paddlefish-dev --clean-cache       # remove shared caches (all projects)
```

To run the command from any directory, symlink it onto `PATH` (it resolves its
own location, so the symlink and `--local`/`--build` keep working):

```sh
ln -s "$PWD/scripts/paddlefish-dev" ~/.local/bin/paddlefish-dev
# or add the scripts directory to PATH:
export PATH="$PWD/scripts:$PATH"
```

The Paddlefish OS images also install `paddlefish-dev` at
`/usr/local/bin/paddlefish-dev` and define the fish abbreviation `m` for it
(`m --gui` expands to `paddlefish-dev --gui`). The GHCR owner is baked into the
image via the `PADDLEFISH_DEV_OWNER` build arg (derived from `origin` by
`scripts/build.sh`; raw `podman build` must pass it), so registry pulls work
from the installed OS. `--local`/`--build` still require a repository checkout.

Images are pulled from GHCR (`ghcr.io/<owner>/paddlefish-dev-<variant>:latest`)
by default; use `--local` (or `--build`) to build them from this repo instead.
Every project directory gets its own container and (with `--podman`) sidecar,
derived from the directory path; `--clean` removes them and `--recreate`
rebuilds the container.
After the last process started by a `paddlefish-dev` session exits, the script
stops that project's container (and its sidecar). It only stops containers
labeled `paddlefish.managed=true`, preserves the container filesystem and
volumes for reuse on the next run, and leaves the container running if any
process remains inside it (including background jobs or manual `podman exec`
sessions). Cleanup is best-effort: it runs on normal exit and catchable
terminal-close signals, but not if the script is killed with `SIGKILL` or
crashes, and concurrent invocations can race. Pass `--keep` or set
`PADDLEFISH_DEV_KEEP=1` to disable auto-stop for a session.

Each successful run records the container kind used for the canonical project
directory (variant/GUI/GPU, podman sidecar, networking, and published ports;
transient flags such as `--local`/`--build` and commands are not recorded).
Use `--profile=NAME` to replay a saved kind for the current directory or an
explicit `--dir`, or `--profile=PATH@NAME` to also set the project directory
(the same as `--dir PATH`). For example:

```sh
./scripts/paddlefish-dev --profile=gpu=nvidia+podman
./scripts/paddlefish-dev --profile=../..@gui
```

Profile names are generated from the kind (`core`, `gui`, `gpu=amd`,
`gpu=nvidia`, plus `+podman`, `+vcs-config`, `+net=host`,
`+port=HOST:CONTAINER`). Profiles cannot be combined with kind flags, but
control flags such as `--local`, `--recreate`, and `--keep` still work. History
is stored under `${XDG_STATE_HOME:-$HOME/.local/state}/paddlefish-dev/`.

`--mount-vcs-config` mounts existing host VCS configuration read-only into the
container: `$XDG_CONFIG_HOME/jj/config.toml`, `$XDG_CONFIG_HOME/jj/conf.d`,
`~/.jjconfig.toml`, `~/.gitconfig`, and `$XDG_CONFIG_HOME/git`. Missing paths
are skipped; SSH keys and credential files are not mounted. The option is part
of the recorded container kind, so toggling it recreates the container.

The dev images include the OpenSSH server and the shared key-only
`10-paddlefish.conf`, but neither the image nor `paddlefish-dev` starts or
enables `sshd`. For direct container SSH access on a server, start the
container with a published port, generate host keys at runtime (`ssh-keygen
-A`), provision `/home/dev/.ssh/authorized_keys`, and run `/usr/sbin/sshd -D
-e` manually.

Fish completion is installed system-wide at
`/usr/share/fish/vendor_completions.d/paddlefish-dev.fish`; non-image hosts can
symlink it into `~/.config/fish/completions/`. Completion suggests saved kinds
for the current directory, or, when the current directory has no history,
nearest-ancestor kinds as `--profile=<relative-path>@NAME` (with descriptions
showing the equivalent `--dir` invocation).
The project directory is bind-mounted at `/workspace` and set as the working
directory; when invoked from a subdirectory of an explicitly selected parent
project (such as `--dir ..` or `--profile=../@NAME`), the session starts in the
matching `/workspace/<relative-path>` instead. Plain invocation from a
subdirectory still creates its own project container. The container hostname is
the directory name. SELinux labeling is
disabled for the container (`--security-opt label=disable`), so host binds and
the Wayland/GPU sockets work without relabeling. `$HOME` is the image's
`/home/dev` (ephemeral per container), so config updates ship automatically with
the image; shell history and `sudo`-installed packages do not survive a
recreate. Package caches live in shared, project-independent volumes (`~/.cache`,
cargo registry/git, npm, bun, pnpm, Go module cache, nvim plugins/LSPs) so they
persist and are reused by every project. The `dev` user has passwordless
`sudo`. Release pins live in `scripts/dev/versions.env`.

With `--podman`, the sidecar runs a nested podman (using `fuse-overlayfs`) and
shares the project directory at `/workspace`, so bind mounts into it from the
sidecar resolve. Short image names resolve to `docker.io` without a TTY prompt
(`registries.conf.d` drop-in). Changing the sidecar's configuration requires
recreating it (`--clean`).

### Build manually

```sh
./scripts/dev/build.sh core        # or: gui | nvidia | all
```

Requires host packages for the GUI/GPU options: `--gui` needs the host Wayland
session, `--gpu=amd` needs the host user in the `video`/`render` groups (used
with `--group-add keep-groups`, crun), and `--gpu=nvidia` needs the CDI
provisioned by the `desktop-nvidia` image.
