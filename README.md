# NixOS workstation configuration

Declarative NixOS configuration for a workstation, with reusable system modules and a separate hardware profile.

The repository manages the operating system, Niri desktop, Noctalia shell,
virtual machines, host security baseline, and user-level desktop settings.
Terminal packages and dotfiles remain integrated from
[terminal-dotfiles](https://github.com/Katossh/terminal-dotfiles).

## Ephemeral Nix packages

The system's `,` command uses `nix-index-database`'s pre-generated command
index through the existing NixOS `programs.comma` integration. Commands such
as `, nft` can therefore resolve against the indexed Nixpkgs package set
without generating `~/.cache/nix-index/files` locally. The database revision
is pinned in `flake.lock` and refreshed when the flake input is updated.

## Repository layout

- `flake.nix`, `flake.lock`: inputs, pinned dependencies, formatter, and host profile output.
- `hosts/workstation/`: host-specific hardware, display topology, and generated hardware details.
- `modules/nixos/`: reusable system-level modules.
- `home/`: Home Manager modules for the configured workstation user.
- `.github/workflows/nixos.yml`: parallel validation and system-build checks.

## Installation

Use [`install.sh`](./install.sh) for one-command deployment. See [`INSTALL.md`](./INSTALL.md) for existing-system updates and a fresh install from the NixOS ISO. The installer refreshes the machine hardware configuration from `/etc/nixos` or the current/mounted system, validates it, and backs up the previous repository copy before replacement. It never partitions or formats disks.

A persistent Tor SOCKS5 client using WebTunnel bridges is configured by the workstation profile. Bridge lines are supplied locally rather than committed; see [`docs/tor-proxy.md`](./docs/tor-proxy.md) for setup and usage.

## DeepSeek Harness

The Home Manager profile installs the `dsh` launcher for the pinned
`@deepseek-ai/dsh@0.3.0-rc.2` npm release. It uses the official Node.js
`26.15.0` Linux x64 binary, pinned by SHA-256, inside a Nix FHS compatibility
environment. The binary is deliberately not stripped or ELF-patched: the
Harness `node-addon-require-builtin` native probe currently rejects a
machine-code pattern emitted by Nixpkgs-built Node.js with GCC 16. The reported
workaround is to run an official Node.js binary; see the
[upstream diagnosis](https://github.com/deepseek-ai/deepseek-harness/discussions/11437).

The Node.js runtime is separate from the workstation's Nixpkgs Node.js
installation. The npm package and its dependencies are downloaded into the
user's npm cache on first launch; the upstream source tree is not vendored
into this repository.

Start the local Web UI with:

```sh
dsh web
```

The upstream default is `127.0.0.1:3080`; `dsh web --no-open` starts it
without opening a browser. This configuration does not create a system
service, open a firewall port, or add an automatic sandbox wrapper.

**Security:** DeepSeek Harness is developer-preview software and has not
undergone a security audit. It can execute model-generated commands and code,
load third-party plugins, and access files, processes, credentials, and network
resources available to the current user. The FHS compatibility environment is
not a security boundary and does not isolate DSH from the host. Use trusted
workspaces, review plugins and proposed commands, and prefer a disposable
container or VM for untrusted tasks. See the upstream
[Safety notice](https://github.com/deepseek-ai/deepseek-harness/blob/master/SAFETY.md).

## User configuration

Personal appearance and selected desktop preferences are managed in
[`home/preferences.nix`](./home/preferences.nix). This file
provides typed options for the Noctalia theme, built-in palette, interface font,
Niri keyboard layout, layout gaps, and per-output display settings. The
workstation login name is set once as `starforge.user.username` in
`hosts/workstation/default.nix`; NixOS, Home Manager, the home directory, and
libvirt authorization derive from it. Physical monitor topology for this
workstation is configured in `hosts/workstation/displays.nix`. See
[`docs/user-configuration.md`](./docs/user-configuration.md) for defaults,
accepted values, ownership boundaries, and safe application instructions.

The repository currently supports one machine profile (`workstation`):
reusable system behavior lives in `modules/nixos/`, hardware-specific facts
live in `hosts/workstation/`, and personal preferences live in Home Manager.
Terminal configuration remains owned by `terminal-dotfiles`.

## Diagnostics and recovery

Use the following read-only commands for routine maintenance:

```sh
nixcfg doctor
nixcfg storage
nixcfg boot
nixcfg recovery
```

The existing `nixcfg status` and `nixcfg audit` commands remain available;
`nixcfg check` evaluates and builds the configuration without activating it.
See [`docs/diagnostics-recovery.md`](./docs/diagnostics-recovery.md) for
result states, exit codes, generation rollback, snapshot limitations, and
host-specific recovery guidance. See [`docs/resource-limits.md`](./docs/resource-limits.md)
for the local AI inference memory-locking limit and verification steps.

## Hardware profile

The host profile targets an AMD Ryzen 5 7600X and its integrated Radeon RDNA2
GPU on an AM5 platform.

- AMD CPU microcode and redistributable firmware are enabled.
- AMD P-State active mode is enabled for modern Ryzen power/performance scaling.
- The workstation uses CachyOS `linuxPackages-cachyos-latest-lto-zen4`: Clang + ThinLTO with the Zen 4 compiler target and no BORE patch. The locked `nix-cachyos-kernel` `release` input currently provides 7.3.7-2, with the matching kernel configuration, patch set, and Nixpkgs revision used for its published binary build. The kernel configuration includes `CONFIG_DEBUG_INFO_BTF`, `CONFIG_BPF`, `CONFIG_BPF_SYSCALL`, and `CONFIG_SCHED_CLASS_EXT`, including the BTF metadata required by `sched_ext`. The upstream flake declares its binary-cache configuration through `nixConfig`; no custom source override or alternate mirror is used.
- The AMDGPU kernel driver is loaded in the initrd for early KMS.
- Mesa graphics acceleration and 32-bit graphics support are enabled.
- Vulkan and VA-API diagnostic tools are installed.
- `amdgpu_top`, `lm_sensors`, `nvme-cli`, `smartmontools`, `pciutils`,
  and `usbutils` provide hardware monitoring and diagnostics.
- GCC, Clang, Rust, Go, Python, and Node.js toolchains are available in the
  reusable flake development shell; jq, yt-dlp, mpv, and Aeri provide JSON
  processing, media downloading, local playback, and a native YouTube Music client.
- Aeri is pinned to an official Linux release; update its version and SHA-256 in
  `modules/nixos/packages/aeri.nix` to upgrade it declaratively.
- llama.cpp is intentionally not installed by NixOS; its build and runtime are managed separately by the workstation user.
- Bluetooth, NetworkManager, UPower, and power-profiles-daemon remain enabled.
- `fwupd` is enabled for firmware updates on devices supported by LVFS.
- `smartd` automatically monitors detected SMART-capable storage devices.
  Warnings are written to the journal and broadcast with the NixOS default
  wall notification handler.
- A monthly Btrfs scrub checks the filesystem mounted at `/`. The home, nix,
  and log subvolumes are on the same Btrfs filesystem, so they do not need
  separate scrub jobs.

Check storage health with `nixcfg storage` for a consolidated, read-only report,
or inspect the underlying services directly:

```sh
sudo systemctl status smartd
sudo journalctl -u smartd
sudo btrfs scrub status /
```

A Btrfs scrub verifies checksums, but this host currently has a single NVMe
device rather than redundant Btrfs copies. It can detect corruption; it cannot
reconstruct a damaged block without a good redundant copy or backup.

Periodic discard/TRIM is not enabled for the LUKS-backed filesystem. The
current LUKS mapping does not pass discard requests through; enabling that
would be a separate encryption-policy decision because discard information
reveals allocation patterns.

The root filesystem uses compress=zstd:1 and noatime. The /home, /nix, and
/var/log subvolumes share the filesystem compression setting but currently
mount with relatime; this repository does not override their per-mount
options. If noatime is required on those subvolumes, set it in the
machine-local hardware configuration and verify the result with `findmnt`.
Level-1 Zstandard compression is a conservative choice that keeps CPU
overhead low while compressing newly written extents. Changing mount options
does not recompress existing data; existing files are compressed only when
rewritten. autodefrag is intentionally omitted to avoid unnecessary write
amplification on a copy-on-write filesystem.

### Btrfs snapshots

Snapper maintains hourly read-only snapshots of the root and home subvolumes.
The retention limits are 6 hourly, 7 daily, 4 weekly, and 6 monthly snapshots.
The separate `/nix` and `/var/log` subvolumes are not included in the root
snapshot. Snapshots share the same physical NVMe device and are not a backup.

A small oneshot service creates `/.snapshots` and `/home/.snapshots` as
dedicated Btrfs subvolumes after local filesystems are mounted. It refuses to
replace an existing ordinary directory at either path. Snapper's timers wait
for this preparation service.

Inspect and create snapshots with:

```sh
sudo snapper -c root list
sudo snapper -c home list
sudo snapper -c home create --description "before large change"
```

Restore individual files from the corresponding
`/.snapshots/<number>/snapshot/` or
`/home/.snapshots/<number>/snapshot/` tree. Snapshots share the same physical
NVMe device and are only rollback points; this repository does not configure
an independent backup destination.

The motherboard's Wi-Fi and Bluetooth devices still depend on the exact
wireless module fitted to the board revision. Redistributable firmware and
the in-kernel drivers are enabled; verify the detected chipset with
`lspci -nnk` and `lsusb` after installation.
 
The host-specific CPU/GPU modules and device udev rules are isolated in
hosts/workstation/hardware.nix. Common hardware capabilities and diagnostic
tools remain in modules/nixos/hardware.nix; filesystem mount and Btrfs scrub
policy live in modules/nixos/storage.nix. The installer refreshes
`hosts/workstation/hardware-configuration.nix` from the current machine
(`/etc/nixos/hardware-configuration.nix`, or `nixos-generate-config` as a
fallback). On a fresh install it generates the file from the filesystems
mounted under `/mnt`. A changed existing file is backed up before replacement.
The file is trackable in Git; review it before committing because it contains
filesystem UUIDs, device paths, and mount topology. This repository is public,
so committing it publishes those machine-specific identifiers.

## Display configuration

The current host's Niri output preference is defined in
`hosts/workstation/displays.nix` and uses the typed
`starforge.user.desktop.monitors` option declared in Home Manager. Run
`niri msg outputs` in a Wayland session to discover connector names and
available modes. Add one attribute per display to configure its mode, scale,
and optional logical position. See
[`docs/user-configuration.md`](./docs/user-configuration.md) for examples.


## Bootloader

The workstation profile uses Limine in UEFI mode with Secure Boot signing.
The NixOS `/boot` partition is FAT32 and is configured through the machine-local
`hosts/workstation/hardware-configuration.nix`; its device path and UUID are
specific to this workstation. Do not copy or reuse those identifiers on
another machine. The file is Git-trackable; because this repository is public,
committing it publishes the machine's filesystem UUIDs and storage topology.

The bootloader configuration does not rewrite the partition table or resize
EFI-related partitions. Adding another operating system's boot entry is a
separate change that must be designed, reviewed, and tested on the target
firmware; this profile configures NixOS single boot.

Limine is configured for Secure Boot signing with the locally provisioned
`sbctl` database key. Key creation and enrollment remain manual workstation
operations; the NixOS configuration signs the Limine EFI executable during
bootloader installation but does not generate or enroll keys automatically.

The Limine interface uses the official
[Catppuccin Frappé Sapphire palette](https://github.com/catppuccin/limine):
the menu branding and help accents use Sapphire, and the graphical terminal
uses the Frappé base, text, and ANSI palettes. These settings are declared
through NixOS' `boot.loader.limine.style` options in
`modules/nixos/boot.nix`; they do not replace Limine's menu layout or add
per-entry icons. The default NixOS boot wallpaper is retained because the
upstream palette theme does not include a wallpaper.

The NixOS configuration enables Limine signing, but the firmware's actual
enforcement state is machine-side and cannot be inferred from a successful
flake evaluation. Before treating Secure Boot as active, verify all three
layers on the workstation:

```sh
sudo sbctl status
sudo sbctl verify
bootctl status
```

The firmware must report Secure Boot enabled in User Mode, and the installed
EFI executables must be signed by an enrolled key. Key generation and
enrollment remain manual operations; this repository does not modify firmware
trust databases during a NixOS rebuild.

**Firmware caveat:** the tested MSI firmware previously reported sbctl quirk
FQ0001, warning that it may execute EFI images despite a Secure Boot policy
violation. Re-check this warning after firmware or sbctl updates; do not
assume fail-closed enforcement solely from the reported Secure Boot state.
Keep a known-good recovery route and do not delete the existing `dbx`
revocation database.
This profile does not configure another operating system's boot entries or
volume encryption.

## Memory and session protection

- Zram swap uses Zstandard and has a maximum logical capacity of 50% of physical
  RAM. This is a capacity limit, not a permanently reserved 16 GB allocation
  on this 32 GB host.
- systemd-oomd monitors machine.slice with a 75% memory-pressure limit held
  for 30 seconds. User slices are deliberately excluded, so OOMD does not
  target the interactive desktop session. If pressure remains high, an eligible
  VM cgroup can be terminated to preserve host responsiveness. This is an
  emergency kill, not a guest ACPI shutdown; avoid overcommitting VM memory
  when guest data is important.
- Noctalia locks the session after 5 minutes of inactivity and powers displays
  off after 6 minutes; the locked-session display-off timeout is 60 seconds.
  It locks before suspend and has no passwordless post-lock grace period.
  Active idle inhibitors, such as video playback, are respected.
- The physical power button is handled by systemd-logind and shuts the
  workstation down (`HandlePowerKey = "poweroff"`). This does not change
  the actions exposed by Noctalia's on-screen power menu.
- Hibernation, hybrid sleep, and suspend-then-hibernate are disabled because
  this host currently has zram only and no persistent swap/resume target.
  Suspend-to-RAM remains available. Add and test persistent swap before
  considering hibernation.

Useful checks: `zramctl`, `swapon --show`, `systemctl status systemd-oomd`,
`oomctl`, `systemd-cgls /machine.slice`, and
`systemctl show machine.slice -p ManagedOOMMemoryPressure -p ManagedOOMMemoryPressureLimit -p ManagedOOMMemoryPressureDurationSec`.

## Virtualisation

The host uses AMD KVM with QEMU and libvirt:

- `kvm-amd` is retained in the generated hardware configuration.
- `virtualisation.libvirtd` provides the system VM daemon.
- QEMU guests run as the dedicated unprivileged `qemu-libvirtd` account.
- `swtpm` is enabled for virtual TPM 2.0 devices, useful for Windows 11 guests.
- OVMF/UEFI firmware is supplied by the QEMU/libvirt module.
- Virt-manager provides the graphical manager.
- SPICE USB redirection is enabled.
- virtiofsd is installed as a vhost-user backend, enabling VirtioFS host-directory sharing in VM definitions.
- The short-lived `libvirtd-config` and `libvirt-default-network` helper units use a shared systemd sandbox: no new privileges, private home/tmp/device views, read-only `/usr`/`/boot`/`/efi`, UNIX-socket-only access, and restrictions on kernel interfaces, namespaces, realtime scheduling, SUID/SGID creation, and writable-executable memory. The long-running `libvirtd` daemon is deliberately not given this blanket profile because it must manage KVM devices, cgroups, and virtual networking.
- Host shutdown requests a guest ACPI shutdown rather than saving guest RAM state; up to two guests are asked to stop concurrently.
- Libvirt management is granted through Polkit to the active local
  configured local user session; the user no longer needs broad `libvirtd` group membership.

Before creating VMs, enable CPU virtualisation (SVM) in the motherboard UEFI.
IOMMU is only needed for device passthrough; it is not required for ordinary
KVM guests. GPU passthrough is deliberately not configured because the
integrated GPU is also driving the host desktop.

The default libvirt NAT network is configured to start automatically
after libvirtd on each boot. The libvirtd service receives `dnsmasq` in its
runtime PATH for DHCP and DNS on that network. The bridge remains subject to
the host firewall; it is not added to `trustedInterfaces`.

Useful checks:

```sh
ls -l /dev/kvm
virsh -c qemu:///system list --all
virsh -c qemu:///system net-list --all
cat /sys/module/kvm_amd/parameters/nested
systemctl status libvirt-default-network.service
systemd-analyze security libvirtd-config.service libvirt-default-network.service
```

Because QEMU runs unprivileged, direct USB/PCI device assignment may require
additional per-device permissions. Do not solve that by running all QEMU
processes as root; add narrowly scoped access for the specific device instead.

### Network emulation and packet capture

GNS3 is installed as a native desktop application with a local NixOS-managed
server:

- The GUI connects to the local server at `127.0.0.1:3080`. The API listens
  only on loopback; no firewall port is opened.
- The NixOS service runs under its dedicated `gns3` account. uBridge,
  Dynamips, and VPCS support are enabled.
- The service receives the `kvm` group so its QEMU nodes can use
  `/dev/kvm`; libvirt access is provided by the existing service integration.
- `inetutils` provides `telnet` for GNS3 node consoles.

Wireshark is installed with its Qt GUI. The NixOS module grants members of the
`wireshark` group network-capture access through the `dumpcap` wrapper.
USB capture is deliberately disabled. After the first rebuild, log out and
back in so the new group membership is applied.

Useful checks:

```sh
systemctl status gns3-server
curl -fsS http://127.0.0.1:3080/v2/version
dumpcap -D
```

### AMD IOMMU

The host is prepared for AMD IOMMU-backed PCI device passthrough. Enable
**IOMMU / AMD-Vi** in the motherboard UEFI. This is separate from **SVM**,
which enables CPU virtualization for KVM.

The current upstream AMD IOMMU driver detects the hardware through the ACPI
IVRS table and initializes when firmware exposes it. No extra
`amd_iommu=on` argument is added: the current upstream kernel parameter list
does not define `on` as a valid value for `amd_iommu=`. Do not use
`amd_iommu=force_enable` to bypass firmware or platform detection.

No PCI device is bound to VFIO, no device IDs are reserved, and no GPU is
detached from the host. This is deliberate: the Radeon iGPU currently drives
the desktop, and there is no dedicated device selected for passthrough. Do
not add `vfio-pci.ids` or early VFIO module binding until a specific device
and its complete IOMMU group have been identified.

After enabling the UEFI setting, reboot and inspect IOMMU initialization and
device groups:

```sh
sudo dmesg | grep -Ei 'AMD-Vi|IOMMU'
find /sys/kernel/iommu_groups/ -type l | sort
lspci -nnk
```

An IOMMU group is the practical isolation unit for PCI passthrough: inspect all
devices in the target group before assigning any of them to a guest. A usable
IOMMU group does not by itself mean that a device is safe to detach from the
host. Keep the integrated GPU and any devices needed for boot, storage,
networking, or input on the host.

The configuration does not set `iommu=pt` or force isolation overrides.
Those options change DMA mapping behavior and should be selected only after
the actual passthrough workload and hardware topology are known.

## Containers

Podman is the host's OCI container runtime; Docker Engine is not enabled.

- Podman is daemonless and intended to be used rootless by the configured workstation user.
- NixOS allocates a subordinate UID/GID range for the user so rootless
  containers and Distrobox can create user namespaces.
- `docker` is provided as a CLI alias for Podman to ease migration of existing
  Docker-oriented commands. This does **not** enable the Docker-compatible API
  socket. The rootful Podman socket is not exposed to the user.
- The default Podman bridge has DNS enabled for Compose workloads.
- Home Manager installs Distrobox for user-managed development environments
  and `podman-compose` as the explicitly selected external provider for
  `podman compose`. Distrobox is explicitly pinned to the Podman backend.
- The rootless `podman-restart.service` user unit is enabled at
  `default.target`. NixOS also enables lingering for the workstation account,
  so its systemd user manager starts at boot without waiting for an interactive
  login. On shutdown, Podman's unit stops its managed containers cleanly.
- Podman's restart unit only starts containers whose restart policy is
  `always` or `unless-stopped`. Set `restart: unless-stopped` for persistent
  services in Compose files, or `--restart=unless-stopped` when creating a
  container with `podman run`.

For containers that already exist, apply the restart policy once as the normal
workstation user (without `sudo`):

```sh
podman ps -aq | xargs -r podman update --restart=unless-stopped
```

This updates the restart policy of every existing rootless container for this
user. It does not recreate containers or alter their images and volumes.
Containers explicitly stopped by the user remain stopped under the
`unless-stopped` policy; use `always` instead only for containers that must
start after every reboot regardless of a previous manual stop.

Verify the service and lingering state with:

```sh
systemctl --user status podman-restart.service
loginctl show-user "$USER" -p Linger
podman ps -a
```

Prefer rootless commands without `sudo`:

```sh
podman info
podman run --rm quay.io/podman/hello
podman-compose version
distrobox create --name fedora-dev --image registry.fedoraproject.org/fedora:latest
distrobox enter fedora-dev
distrobox list
```

Distrobox environments are user containers, not virtual machines: they share
the host kernel and integrate with the user's home directory and desktop.
Use the existing KVM/libvirt stack when stronger isolation or a separate
kernel is required. Container images and writable layers are stored in the
user's Podman storage, outside the Nix store.

The NixOS Podman module provides a rootless per-user API socket at
`$XDG_RUNTIME_DIR/podman/podman.sock`; it is scoped to this user's containers.
The Docker-compatible system-wide `/run/docker.sock` alias is not enabled,
and the user is not added to the rootful `podman` group. When an application
needs the Docker API, point it at the rootless socket with
`DOCKER_HOST=unix://$XDG_RUNTIME_DIR/podman/podman.sock` rather than granting
it access to the rootful socket.

After the first switch that adds the subordinate ID mapping, log out and back
in before creating rootless containers. Verify the mapping and runtime with:

```sh
grep "^$(id -un):" /etc/subuid /etc/subgid
podman info --debug
```

### Protect Home Manager files from container ownership changes

Rootless containers use subordinate UID/GID mappings. A container user such as
UID 999 can therefore appear on the host as a numeric owner such as UID 100999.
Podman's `:U` bind-mount option recursively changes ownership of the host-side
source directory to match the container's mapped UID/GID. Do not use `:U` on
`$HOME`, `$HOME/.config`, or any directory containing files managed by Home
Manager. Use a dedicated application-data directory or a named Podman volume
instead. See the [Podman volume documentation](https://docs.podman.io/en/latest/markdown/podman-pod.unit.5.html).

If Home Manager reports `Permission denied` while creating a link under
`~/.config`, inspect the exact parent directory with `namei -l PATH`. Restore
ownership only on the directory that Home Manager must write into; do not
recursively change ownership of the whole home or `.config` tree. The`install.sh` switch path now checks the parent directories of declared
Home Manager targets and stops before activation when one is not writable.

### Bubblewrap

The workstation installs a small `bwrap` command dispatcher on top of the
unprivileged Bubblewrap engine. The module lives in
`modules/security/bubblewrap/`: `default.nix` packages the command, while
`bwrap.sh` defines its profiles. The lower-level engine remains available as
`bubblewrap` for advanced manual invocations.

The profiles are explicit and opt-in:

| Command | Filesystem | Network | Intended use |
| --- | --- | --- | --- |
| `bwrap dev PROJECT -- COMMAND` | Selected project read-write | Disabled | Builds and tests |
| `bwrap dev --home [PROJECT] -- COMMAND` | Host home read-write except protected credential/browser paths; optional project read-write | Disabled | Editors and interactive development tools |
| `bwrap dev --network PROJECT -- COMMAND` | Selected project read-write | Host network | Fetching dependencies or networked tests |
| `bwrap network -- COMMAND` | Nix store plus private temporary files | Host network | Network clients without home access |
| `bwrap network --workspace DIR -- COMMAND` | Optional workspace read-only | Host network | Running a local tool that only needs input files |
| `bwrap isolated -- COMMAND` | Nix store plus private temporary files | Disabled | Running store-installed command-line tools |
| `bwrap isolated --workspace DIR -- COMMAND` | Optional workspace read-only | Disabled | Inspecting/running a local executable without allowing it to alter its directory |

Examples:

```sh
# Rust: use an existing Cargo registry cache; keep the project writable.
bwrap dev --cargo-cache ~/Projects/my-rust-app -- cargo test --offline

# C++: compile inside the project workspace.
bwrap dev ~/Projects/my-cpp-app -- cmake --build build

# Explicitly permit network access when dependencies must be fetched.
bwrap dev --network --cargo-cache ~/Projects/my-rust-app -- cargo fetch

# Run a network client without exposing the home directory.
bwrap network -- curl https://example.com

# Run a local executable with its workspace mounted read-only.
bwrap isolated --workspace ~/Downloads/test-area -- ./unknown-program

bwrap help
```

The sandbox starts from Bubblewrap's empty mount namespace. It mounts the Nix
store read-only, creates private `/proc`, `/dev`, and `/tmp`, and exposes only
the selected workspace by default. The workspace is the only persistent
writable path in the default `dev` profile. The host home directory, `/run`,
session sockets, and arbitrary host environment variables are not mounted or
inherited.

The opt-in `dev --home` mode additionally mounts the host home directory
read-write for interactive tools that need normal user configuration and
application state. It masks known credential stores and sensitive application
data, including `.ssh`, `.gnupg`, `.aws`, `.azure`, `.kube`, `.docker`,
`.password-store`, browser profiles, GitHub CLI credentials, cloud CLI
credentials, password-manager data, and keyrings. Ordinary paths such as
`.config/zed`, `.local/share/zed`, `.cache`, and project directories remain
available. The home mount is deliberately broad: any sensitive path not in the
explicit deny list is visible and writable, so review the list before using
this mode with untrusted code. Workspace arguments remain a separate trust
boundary and cannot overlap a protected path. The command's `PATH` is rebuilt
from host PATH entries that resolve into `/nix/store`; a small allowlist of
compiler/build variables is passed to `dev`.

`dev` disables networking by default. Use `--network` only when the build
really needs it. Network-enabled profiles share the host network namespace:
they can reach not only the Internet, but also LAN and localhost services
reachable from the host. They do not receive host network sockets or the
host's filesystem.

`--cargo-cache` is an explicit convenience option for Rust development. It
mounts only `~/.cargo/registry` read-write; it does not expose
`~/.cargo/config.toml`, Cargo credentials, or the Git checkout cache. Since
sandboxed code can modify this shared registry cache, use the option only
with projects you trust. Without it, Cargo's home is temporary and disappears
when the sandbox exits.

The Nix store is readable in every profile, so do not put secrets in the Nix
store. These profiles are command-line isolation conveniences, not virtual
machines or a defence against kernel vulnerabilities. Use a VM for code that
must be isolated from a potentially hostile kernel-level workload.
## Security baseline

- The NixOS firewall is explicitly enabled. No inbound ports are opened
  globally. The llama.cpp API's TCP port `1234` and LocalSend's TCP/UDP port
  `53317` are allowed only for IPv4 traffic entering `wlp7s0` from
  `192.168.0.0/24`; do not add router port-forwards for these services.
- The OpenSSH server is explicitly disabled; this machine does not accept
  inbound SSH sessions. This does not prevent outbound SSH when a client is installed.
- The existing iptables-based firewall backend is retained for compatibility
  with libvirt networking; nftables can be evaluated separately.
- Kernel image protection is enabled.
- Auditd records privileged command execution for both 64-bit and 32-bit
  processes.
- Kernel pointer and dmesg exposure are restricted; ptrace is limited to the
  normal parent/child model; unprivileged BPF is disabled.
- Kernel Lockdown is not forced into integrity/confidentiality mode. Either
  forced mode gates module loading on signatures trusted by the running kernel,
  even without `module.sig_enforce=1`. Nixpkgs module-signature support and
  the trusted-certificate bundle embedded in the kernel remain enabled; strict
  runtime enforcement is not forced before the required module set is verified.
- Filesystem protections for symlinks, hardlinks, FIFOs, and regular files
  are explicitly enabled.
- IPv4/IPv6 redirect acceptance and IPv4 source routing are disabled.
- Sudo requires a password, forces a pseudo-terminal, limits password retries
  to three, and limits credential caching to five minutes.
- Nix builds remain sandboxed; only root and wheel members may use the daemon,
  while only root is a trusted Nix user.
- AppArmor enforces the existing `curl` profile. Firefox, Chromium,
  LocalSend, Telegram, Discord, mpv, yt-dlp, FFmpeg, jq, btop, fastfetch,
  pavucontrol, virt-manager, Neovim, VS Code, and Zed have
  separate complain-mode profiles. Selected profiles explicitly deny direct
  access to developer credentials; editor and VM-management profiles remain
  observational pending workstation runtime review.
- Firejail is enabled for explicit per-command sandboxing. No applications are
  automatically wrapped; the user chooses which processes to launch through it.
- USBGuard runs with a default-allow policy. It preserves devices already
  connected at daemon startup, evaluates newly inserted devices against its
  rule file, and allows unmatched devices. It is an audit/selective-control
  layer here, not a USB allowlist or a guarantee against spoofed BadUSB devices.
  Only root can use its IPC interface; the D-Bus interface is disabled.
- Limine Secure Boot signing is configured and expects manually provisioned
  `sbctl` keys. Actual firmware enforcement must be checked on the machine;
  removing the forced kernel Lockdown level does not itself change firmware
  key enrollment. See the Secure Boot caveat above.
- The Linux root and Btrfs data subvolumes remain inside the existing LUKS
  container. TPM-backed unlocking is not configured yet.

This is a workstation baseline, not a claim of complete isolation. The
Noctalia session is configured to lock after five minutes of inactivity, turn
the displays off after six minutes, and lock before suspend.
TPM-backed LUKS unlocking remains a separate, not-yet-provisioned stage:
the passphrase path is retained until PCR policy and recovery are tested.
IOMMU is
enabled as a base facility, but actual PCI passthrough remains unconfigured
until a suitable device and its complete IOMMU group are reviewed. Kernel
module locking remains intentionally omitted because this workstation needs
runtime hardware, networking, Bluetooth, and KVM modules.

### P0 security audit

Run `nixcfg audit` to collect read-only diagnostics for Secure Boot,
AppArmor, USBGuard, CPU mitigations, AMD P-State, sysctl hardening, and AMD
IOMMU. The command does not modify system configuration or security policy;
root-only checks use sudo and refresh the sudo timestamp. See
[`docs/security-audit.md`](./docs/security-audit.md) for the review procedure
and the safety gates before tightening any policy.

### AppArmor

AppArmor is enabled through the NixOS module. It activates the AppArmor LSM,
loads declared policies at boot, and provides the management utilities. A
reboot is required the first time this LSM is enabled.

The Nixpkgs `curl` executable runs under an **enforced** profile. It can
read the immutable Nix store, use DNS and ordinary IPv4/IPv6 TCP/UDP networking,
and read or write files in the invoking user's home directory. It is explicitly
denied access to `.ssh`, `.gnupg`, `.aws`, GitHub CLI credentials, and
Google Cloud credentials. Writes outside the home and temporary directories
are denied by default.

Separate profiles are also loaded for:

- **Firefox and Chromium:** `complain` mode, with access to their own browser
  state/cache and Downloads explicitly allowed. Direct reads and writes to
  selected developer credential stores (`.ssh`, `.gnupg`, `.aws`,
  `.config/gh`, `.config/gcloud`, `.kube`, Docker config, SOPS age keys,
  and `.password-store`) are explicitly denied. Explicit `deny` rules remain
  effective even in complain mode; other unlisted operations are logged but
  allowed.
- **LocalSend, Telegram, Discord, and mpv:** `complain` mode with application
  state, normal media/download paths, desktop IPC, and required device access
  described in their individual profiles. These are still observation profiles,
  not enforced sandboxes.
- **yt-dlp and FFmpeg:** `complain` mode. yt-dlp has explicit media output
  locations and denies direct access to selected browser cookie stores.
  Standalone FFmpeg has media read/write paths, optional render-device access,
  and network client rules. When yt-dlp launches FFmpeg, the existing
  `ix` execution rule deliberately keeps that child in yt-dlp's profile.
- **jq:** `complain` mode with read-only home-file access and no network
  permissions declared. Its explicit credential denials remain effective;
  ordinary unmatched operations are logged but allowed.
- **btop and fastfetch:** `complain` mode with read-only process and hardware
  telemetry paths; btop may write its own configuration/cache. Neither profile
  declares network access.
- **pavucontrol:** `complain` mode with its own settings file and the user
  session's audio, IPC, and display sockets.
- **virt-manager:** `complain` mode with its application state and the local
  libvirt management socket. It is a complex GTK/Python frontend that launches
  helpers and connects to hypervisor services; review those process workflows
  before considering enforcement.
- **Neovim, VS Code, and Zed:** `complain` mode with no
  hard-coded credential denies. These editors launch shells, language servers,
  build scripts, Git/SSH and extensions, so their actual process trees must be
  reviewed before introducing enforcing restrictions.

Local AI workloads are expected to run in Podman containers. Their
AppArmor policy should be reviewed at the container boundary rather than
attached to a host executable.

These profiles are a staging baseline, not full application confinement:
complain mode does not block ordinary unmatched operations. Explicit `deny`
rules remain effective. Do not promote a profile to `enforce` until observed
accesses and normal workflows have been reviewed on the workstation.

After deploying, verify the loaded profiles and inspect AppArmor events:

```sh
sudo aa-statussudo systemctl status apparmor.service
sudo journalctl -k -b --grep='apparmor="ALLOWED"'
sudo journalctl -k -b --grep='apparmor="DENIED"'
```

The existing `curl` profile deliberately protects credential directories even
though it allows other home-directory files. Do not add exceptions for those
paths just to silence denials; review the affected command and adjust only
when access is genuinely required. `killUnconfinedConfinables` remains
disabled so profile changes do not terminate already-running desktop processes.

### Firejail

Firejail is enabled with the NixOS option
`programs.firejail.enable = true` in `modules/nixos/security.nix`.
This installs the `firejail` command and NixOS's root-owned setuid launcher.
The NixOS option is disabled by default upstream; this workstation explicitly
enables it.

No `programs.firejail.wrappedBinaries` are configured. Existing applications
are not silently redirected through Firejail: launch only the applications
you choose through the sandbox. For an AppImage:

~~~sh
chmod +x ./application.AppImage
firejail --appimage --private --net=none ./application.AppImage
~~~

`--appimage` enables Firejail's AppImage handling, including
`no_new_privs` and a default capability filter when started as a regular
user. `--private` gives the process a temporary private home directory;
data written there is not retained in the normal home directory.
`--net=none` disables network access. Remove that option only when the
application genuinely needs networking. Do not run Firejail or the AppImage
with `sudo`.

Firejail adds Linux namespace and syscall/capability restrictions, but it is
not a virtual machine or a guarantee that an application cannot interact with
the logged-in desktop session. Graphical applications may need access to
Wayland/X11, portals, or session D-Bus; grant only the integration required
for the workflow. Review the application's provenance before running it:
sandboxing is defence in depth, not a reason to trust an unknown binary.

### USBGuard

USBGuard is enabled with a **permissive default-allow policy**, not a device
allowlist. Existing devices retain their current authorization state when the
daemon starts. Newly inserted devices are evaluated against the mutable
`/var/lib/usbguard/rules.conf`; when no rule matches, the default policy allows
the device. No D-Bus interface is enabled, and only root is allowed to use the
USBGuard IPC interface.

This provides device inventory, event visibility, and the option to add
specific manual rules without automatically blocking unknown keyboards,
mice, storage devices, or other peripherals. USB descriptors can be spoofed,
so this policy is not a guarantee against BadUSB.

Useful commands:

```sh
sudo usbguard list-devices
sudo usbguard list-rules
sudo usbguard watch
sudo journalctl -u usbguard -b
```

## Isolated Arch gaming container

Use `arch-gaming` for a rootless Podman environment intended to run games
without exposing the host HOME or broad desktop/session mounts. It passes
through only the AMDGPU render node and the Wayland/PipeWire sockets needed
for graphics and audio; it does not use Distrobox. The container has its own
persistent Podman HOME volume and no CPU or memory quota.

See [docs/arch-gaming.md](./docs/arch-gaming.md) for the security boundary,
lifecycle commands, networking modes, and limitations.

## Desktop

- Niri is enabled at the NixOS level so greetd can launch the session.
- libinput's mechanical button debounce is bypassed for mouse-class devices so rapid physical button transitions reach the compositor. This also exposes genuine switch chatter from worn buttons; the workaround uses an internal libinput quirk that may change across libinput releases. Re-enter the Niri session after switching the system generation so libinput reloads it.
- Home Manager owns and validates the generated Niri KDL configuration.
- Noctalia is configured through its Home Manager module and validates its TOML.
- Noctalia uses the Catppuccin built-in palette and Inter as its system-installed interface font.
- LocalSend is installed for cross-platform LAN file sharing.
- Blender is installed system-wide, exposing both the `blender` command and its desktop launcher.
- An Anime Game Launcher is installed system-wide from Flathub as a Flatpak via nix-flatpak. Run `flatpak update` to update it; grant access through Flatseal if it needs to reuse a game directory outside its default filesystem permissions.
- Steam is installed system-wide from Flathub as a Flatpak via nix-flatpak; the native NixOS Steam module is removed. Flatpak Proton-GE and the Gamescope runtime extension matching Steam's Freedesktop runtime (`26.08`) are managed alongside it. Select `GE-Proton… (Flatpak)` in a game's **Properties → Compatibility** before using `gamescope -- %command%` in its Launch Options. Proton-GE is an unofficial community build.
- Steam Flatpak receives additional read/write access to `xdg-data/Steam` (`~/.local/share/Steam`) so the previous native Steam library can be added under **Settings → Storage**. Removing native Steam from NixOS does not delete the downloaded game files. Do not run both Steam clients against the same library at the same time.
- v2rayN and Xray are installed system-wide by NixOS; Home Manager provisions v2rayN's per-user core lookup symlink, routing assets, and import helper.
- The session locks after five idle minutes, turns displays off after six,
  and locks before suspend with no passwordless grace period.
- Kitty and Zsh configuration remain owned by terminal-dotfiles to avoid
  competing Home Manager definitions.

After applying the system generation, verify Blender's executable and desktop
entry:

```sh
command -v blender
test -x /run/current-system/sw/bin/blender
test -f /run/current-system/sw/share/applications/blender.desktop
```

If the desktop launcher was already running during the update, restart it or
re-enter the Niri session so it refreshes its application index.

Noctalia is pinned to its `cachix` branch. Its Nixpkgs input deliberately does
not follow the root Nixpkgs input: this preserves derivation compatibility
with the Noctalia Cachix binary cache. The nested Nixpkgs revision is pinned
in `flake.lock`.

## Development tools

- The system-wide graphical editors are Zed and Visual Studio Code.
- GitHub CLI (`gh`) is enabled through Home Manager and is available in
  normal terminal sessions. Authenticate interactively with `gh auth login`;
  credentials are not stored in this repository.

OpenCode CLI/Desktop, `gemini-cli`, and Antigravity CLI/IDE are not part of this
configuration. DeepSeek Harness is installed through the `dsh` launcher
described above. Hermes Agent's CLI and native Desktop GUI are installed
through the upstream Home Manager module. The GUI shares the CLI's
`~/.hermes` configuration, credentials, sessions, skills, and memory; its
Electron application is built from source by Nix, so the first system build
has a substantially larger closure than a CLI-only installation. The Hermes
gateway service remains disabled.

## CI and build caching

GitHub Actions runs two independent jobs in parallel:

1. **Validate Nix configuration** formats maintained Nix files, runs
   `statix` and `deadnix` using the flake's pinned development shell, runs
   `nix flake check --no-build`, and explicitly evaluates the complete
   workstation system derivation. This validates the NixOS and Home Manager
   option graph without compiling the operating system.
2. **Build workstation system** builds the full
   `nixosConfigurations.workstation.config.system.build.toplevel` closure.
   This remains the expensive integration check.

Both jobs use the committed `flake.lock`; normal CI does not update
dependencies. The full build uses Nix's `--fallback` option so a temporary
binary-cache transfer failure can fall back to building an unavailable
substitute from source. It limits Nix to one derivation at a time and two
build cores, avoiding simultaneous large source builds (notably the custom
CachyOS kernel and Firefox) on the hosted runner. Build logs are kept concise;
Nix still reports the failing derivation and its error when a build fails.

The build can also use a public Cachix binary cache to reuse store paths
between runs. Pull requests receive read-only cache access. Only pushes to
`main` receive the cache write token and can publish build results.

### Enable the Starforge Cachix cache

Cachix is optional until configured. To enable it:

1. Create a **public** cache named `starforge` at
   [app.cachix.org](https://app.cachix.org/).
2. In the repository, open **Settings → Secrets and variables → Actions**.
3. Add a repository variable named `CACHIX_CACHE_NAME` with value `starforge`.
4. In the same settings page, add a repository secret named
   `CACHIX_AUTH_TOKEN` using a per-cache token with write access to that cache.
   Cachix manages signing keys for managed caches; no separate signing key is
   required.

When the cache-name variable is absent, the workflow skips Cachix and still
builds normally using the configured Nix substituters. Pull-request workflows
never receive or use the write token; they use the public cache in read-only
mode. On pushes to `main`, the workflow checks whether the write token exists
before enabling publishing. If the secret is missing, it emits a warning and
continues with read-only cache access instead of failing the build. The cache
must be public for token-free reads from CI.

The cache name is not a secret. Keep `CACHIX_AUTH_TOKEN` only in GitHub
Actions secrets; never commit it to the repository or place it in the Nix
store. Use a per-cache token limited to write access for the `starforge`
cache.

The first trusted build on `main` populates the cache. Subsequent CI runs can
download matching store paths rather than rebuilding them. A changed input,
compiler, or derivation may still require new builds.

To let the workstation consume the same public cache, install the Cachix CLI
and run:

```sh
cachix use starforge
```

Review the generated Nix configuration before applying it declaratively to
the host.

The jobs are separate checks. Configure the repository ruleset for `main`
to require both `Validate Nix configuration` and `Build workstation system`
before merging. Review approvals can remain at zero if solo maintenance is
preferred; required checks and required reviews are separate controls.

GitHub Actions dependencies are checked weekly by Dependabot. A separate
weekly workflow runs `nix flake update`, opens or refreshes a reviewable PR,
and manually dispatches the NixOS validation/build workflow for that branch.
It never merges updates automatically.

CI never activates a NixOS generation or deploys to the workstation.

## Static analysis

The flake exports two development shells from the locked Nixpkgs revision:

- `default` is intentionally lightweight and contains only `statix` and
  `deadnix`. CI uses it for repository static analysis.
- `general` is a reusable programming environment with Rust, Python, Go,
  JavaScript/TypeScript, C/C++, Nix, and shell tooling. It also provides common
  native libraries used by Rust crates and Python packages.

Enter the general-purpose shell from the repository root:

```sh
nix develop .#general
```

It can also be used from any working directory without entering this repository:

```sh
nix develop github:Katossh/shiny-rotary-phone#general
```

The system configuration keeps editors and workstation utilities globally
available; language compilers and runtimes are supplied by this shell instead.
For project-specific work, a project's own flake and lock file should still
define any different compiler versions or additional native dependencies.

Formatting and static analysis cover tracked Nix files, including
`hosts/workstation/hardware-configuration.nix` once you choose to add it.
`install.sh` refreshes that file from the current system and preserves a
backup before replacing changed content. Review its hardware identifiers and
the public-repository privacy implications before committing it. See
[`INSTALL.md`](./INSTALL.md) for the workflow. Run these checks before opening
a PR:

```sh
mapfile -t nix_files < <(git ls-files "*.nix")
nix fmt -- "${nix_files[@]}"
nix develop path:.#default
for nix_file in "${nix_files[@]}"; do
  statix check "$nix_file"
done
deadnix --fail "${nix_files[@]}"
```

## Validate and build locally

Run these commands from the repository root:

```sh
mapfile -t nix_files < <(git ls-files "*.nix")
nix fmt -- "${nix_files[@]}"
nix flake check path:. --no-build --no-update-lock-file --show-trace
nix build path:.#nixosConfigurations.workstation.config.system.build.toplevel --no-link
```

The Niri Home Manager module validates generated KDL, and the Noctalia module
validates generated settings during the build.

## Apply safely

First build the new system, then activate it as a test: