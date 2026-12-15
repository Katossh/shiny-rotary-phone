# Isolated Arch gaming environment

The `arch-gaming` command runs a plain rootless Podman container. It does
**not** use Distrobox: Distrobox is designed for host integration and normally
bind-mounts host directories and desktop sockets.

## Lifecycle

Run these commands from the NixOS Wayland session:

```sh
arch-gaming build
arch-gaming enter
```

The first command builds the Arch image with the official multilib-enabled
Arch base. The second opens a shell as the unprivileged `gamer` user. The HOME
is stored in the named Podman volume `arch-gaming-home`, not in a bind-mounted
host directory. For AppImages, use their `--appimage-extract-and-run` option;
`/dev/fuse` is deliberately not exposed.

Other commands:

```sh
arch-gaming install steam
arch-gaming upgrade
arch-gaming offline
arch-gaming status
arch-gaming reset-image
arch-gaming destroy
```

- `install` installs packages into a customized image. Example:
  `arch-gaming install steam`.
- `upgrade` runs `pacman -Syu` against the customized image.
- `offline` starts with `--network=none`.
- `reset-image` discards package changes but preserves the HOME volume.
- `destroy` permanently deletes the HOME volume after confirmation.

The container is session-scoped and removed when its shell exits. The named
HOME volume persists. The image's package state persists separately in
`localhost/arch-gaming:state`.

## Host access deliberately granted

The container receives only:

- `/dev/dri/renderD128` (or the path selected with
  `ARCH_GAMING_RENDER_NODE`) for direct AMDGPU rendering;
- the active Wayland socket, mounted at a fixed private path;
- PipeWire and PulseAudio-compatible sockets, when present, for audio;
- a Podman-managed named volume for `/home/gamer`.

There are no bind mounts of the host HOME, `/`, `/nix`, `/dev`, `/sys`,
`/tmp`, or the whole `/run/user/$UID`. The host D-Bus socket, Docker/Podman
socket, SSH agent, browser profiles, and host project directories are not
passed through. Applications that require host portals or host D-Bus
integration will not work unless a narrowly scoped interface is deliberately
added.

Wayland and PipeWire are still IPC interfaces exposed to the container; they
are necessary for desktop presentation and sound. PipeWire access may include
audio capture sources, depending on the host's session policy. Do not treat
these sockets as harmless file mounts.

## Isolation and performance

The container is rootless and uses private user, PID, IPC, UTS, cgroup, and
network namespaces. The game process runs as UID 1000 inside the container,
with all Linux capabilities dropped, `no-new-privileges`, and Podman's
default seccomp policy. It is not privileged and does not disable AppArmor.

The GPU is not virtualized: Mesa/Vulkan in Arch talks directly to the host
kernel's AMDGPU render node. No CPU or memory quota is imposed. Namespace and
container overhead should be negligible for gaming compared with a VM; there
is no emulated GPU.

The normal `enter` command uses Podman's isolated bridge network for online
games. This is not the host network namespace, but online workloads can still
reach external services and may be able to reach LAN services through NAT.
Use `arch-gaming offline` for games that do not need networking.

## Boundaries and limitations

This is stronger isolation than Distrobox, but it is not a VM and shares the
host kernel. A kernel, GPU-driver, Wayland, or PipeWire vulnerability could
still affect the host. A compromised game can modify its persistent gaming
HOME volume and may persist there across sessions, but it is not given direct
access to the host HOME or other host directories.

Game controllers are not passed through by default: exposing all of
`/dev/input` would also expose keyboard input. If controller support is
needed, pass only the specific controller device after identifying it.

Files are not shared automatically. Transfer files explicitly with
`podman cp` while a session is running, or download them from inside the
container. Do not bind-mount the host Downloads or game-library directories
into this environment if the purpose is to test untrusted software.
