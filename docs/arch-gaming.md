# Isolated Arch gaming environment

The `arch-gaming` command runs a plain rootless Podman container under a
**dedicated, password-locked NixOS user named `arch-gaming`**. It does not use
Distrobox: Distrobox is designed for host integration and normally bind-mounts
host directories and desktop services.

## Lifecycle

After applying the NixOS and Home Manager configuration, run these commands
from the Niri Wayland session:

```sh
arch-gaming build
arch-gaming run
```

The first command builds the official Arch multilib-enabled image. The second
starts an interactive container session as the unprivileged `gamer` user with
networking disabled by default. Use `arch-gaming online` only when the game
needs network access. `arch-gaming` without a subcommand is equivalent to
`arch-gaming run`.
The HOME is stored in the named Podman volume `arch-gaming-home`, not in a
bind-mounted host directory.

Other commands:

```sh
arch-gaming install steam
arch-gaming upgrade
arch-gaming offline
arch-gaming online
arch-gaming copy-in ~/Downloads/game.AppImage /home/gamer/
arch-gaming status
arch-gaming reset-image
arch-gaming destroy
```

- `install` installs packages into a customized image.
- `upgrade` runs `pacman -Syu` against the customized image.
- `run`, `enter`, and `offline` start with `--network=none`.
- `online` uses Podman's isolated bridge network for online games.
- `copy-in` explicitly transfers one host file into a running session; it
  does not create a shared host directory.
- `reset-image` discards package changes but preserves the HOME volume.
- `destroy` permanently deletes the HOME volume after confirmation.

The container is session-scoped and removed when its shell exits. The named
HOME volume persists. The image's package state persists separately in
`localhost/arch-gaming:state`.

## Host access deliberately granted

The container receives only:

- `/dev/dri/renderD128` for direct AMDGPU rendering;
- `/dev/ntsync`, when available, for Wine/Proton synchronization;
- the active Wayland socket, mounted at a fixed private path;
- PipeWire and PulseAudio-compatible sockets, when present, for audio;
- a Podman-managed named volume for `/home/gamer`.

The host account `arch-gaming` owns its own rootless Podman storage under
`/var/lib/arch-gaming`. It is not a member of `wheel` and has no access to
the workstation user's home directory. The container does not receive a bind
mount of `/var/lib/arch-gaming`; only the named volume is mounted as its HOME.

There are no bind mounts of the workstation HOME, `/`, `/nix`, `/dev`,
`/sys`, `/tmp`, or the whole `/run/user/$UID`. The host D-Bus socket,
Docker/Podman socket, SSH agent, browser profiles, and host project directories
are not passed through. Applications that require host portals or host D-Bus
integration will not work unless a narrowly scoped interface is deliberately
added.

At launch, the wrapper temporarily grants the dedicated account ACL access to
the specific Wayland/PipeWire socket files and execute-only traversal of their
parent runtime directories. It removes those ACL entries when the session
ends; if the process is killed before cleanup, the entries disappear when the
desktop runtime directory is removed at logout. Cleanup may ask for sudo
authorization again if the cached ticket expired during a long gaming session.
The host D-Bus socket is never granted.

Wayland and PipeWire are still IPC interfaces exposed to the container; they
are necessary for desktop presentation and sound. PipeWire access may include
audio capture sources, depending on the host's session policy. Do not treat
these sockets as harmless file mounts.

## Isolation and performance

Podman runs rootless as the separate `arch-gaming` host account and uses
private user, PID, IPC, UTS, cgroup, and network namespaces. The game process
runs as UID 1000 inside the container, with all Linux capabilities dropped,
`no-new-privileges`, and Podman's default seccomp policy. The container is
not privileged and does not disable AppArmor.

The GPU is not virtualized: Mesa/Vulkan in Arch talks directly to the host
kernel's AMDGPU render node. NTSync is passed through when the host device is
available. No CPU or memory quota is imposed. Namespace and container
overhead should be negligible for gaming compared with a VM; there is no
emulated GPU.

The default `enter` command uses `--network=none`. The opt-in `online`
command uses Podman's isolated bridge network. This is not the host network
namespace, but online workloads can still reach external services and may be
able to reach LAN services through NAT.

## Boundaries and limitations

This is stronger isolation than Distrobox, but it is not a VM and shares the
host kernel. A kernel, GPU-driver, Wayland, or PipeWire vulnerability could
still affect the host. A compromised game can modify its persistent gaming
HOME volume and may persist there across sessions, but it is not given direct
access to the workstation user's files or other host directories.

Game controllers are not passed through by default: exposing all of
`/dev/input` would also expose keyboard input. If controller support is
needed, pass only the specific controller device after identifying it.

Files are not shared automatically. Transfer them explicitly with
`arch-gaming copy-in` or download them from inside the container. Do not
bind-mount the host Downloads or game-library directories into this
environment if the purpose is to test untrusted software. For AppImages, use
their `--appimage-extract-and-run` option; `/dev/fuse` is deliberately not
exposed.
