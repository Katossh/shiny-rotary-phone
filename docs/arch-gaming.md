# Isolated Arch gaming environment

`arch-gaming` runs a rootless Podman container under a dedicated, password-locked NixOS account. It uses a persistent named HOME volume and does not use Distrobox.

## Commands

```sh
arch-gaming build
arch-gaming run
arch-gaming online
arch-gaming install steam
arch-gaming upgrade
arch-gaming status
arch-gaming reset-image
arch-gaming destroy
```

- `build` creates the Arch multilib image; `run` starts an interactive session.
- `run`, `enter`, and `offline` use `--network=none`.
- `online` uses Podman's isolated bridge network. It is not host networking, but can reach external and potentially LAN services.
- `install` and `upgrade` modify the customized image.
- `reset-image` discards image package changes but preserves the HOME volume.
- `destroy` deletes the persistent HOME volume after confirmation.
- `copy-in SOURCE DEST` explicitly copies a file into a running session.

The container is removed when its shell exits. Its HOME volume and customized image persist independently.

## Access and isolation

The container runs as UID 1000 inside a rootless Podman environment owned by the separate `arch-gaming` host account. It receives private user, PID, IPC, UTS, cgroup, and network namespaces; all Linux capabilities are dropped, `no-new-privileges` is enabled, and Podman's default seccomp policy remains active.

Only the AMDGPU render node, optional `/dev/ntsync`, the active Wayland socket, PipeWire-compatible audio sockets, and the named HOME volume are passed through. The wrapper grants temporary ACL access to the required desktop sockets and removes it when the session ends.

The workstation HOME, project directories, host D-Bus, SSH agent, container sockets, and broad host paths are not mounted. Controllers are not passed through by default; do not expose all of `/dev/input` because that also exposes keyboard input.

## Limitations

This is container isolation, not a VM: games share the host kernel and GPU driver. Wayland and PipeWire are intentional IPC interfaces and should be treated as part of the trust boundary. Network-enabled games may reach LAN services.

Untrusted software can modify its persistent gaming HOME. Transfer files explicitly rather than bind-mounting host directories. AppImages should use `--appimage-extract-and-run`; `/dev/fuse` is not exposed.
