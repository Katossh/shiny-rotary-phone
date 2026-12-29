# Installation

This repository configures one AMD workstation profile. It is not a universal installer.

## Existing NixOS system

```sh
git clone https://github.com/Katossh/shiny-rotary-phone.git ~/nixos-config
cd ~/nixos-config
sudo ./install.sh
```

The installer refreshes `hosts/workstation/hardware-configuration.nix` from the running system, validates it, backs up a changed copy, then builds and activates the flake using the existing lock file.

To test a generation without making it the default boot entry:

```sh
sudo ./install.sh --test
```

After checking the system, apply it permanently:

```sh
sudo ./install.sh --switch
```

Update an existing checkout with `git pull --ff-only` before running the installer.

## Fresh installation

1. Boot the official NixOS x86_64 installer in UEFI mode and connect to the network.
2. Partition and format the target disk yourself. Create a FAT32 EFI System Partition and a supported root filesystem (Btrfs, ext4, or XFS).
3. If the root filesystem is encrypted, open the LUKS container.
4. Mount the root at `/mnt`, the EFI partition at `/mnt/boot`, and any separate filesystems at their intended paths.
5. Fetch the source with Nix's built-in downloader and run the installer.
   This works on the official NixOS ISO without Git, curl, or wget:

```sh
source="$(nix --extra-experimental-features nix-command eval --raw --impure \
  --expr '(builtins.fetchTarball "https://github.com/Katossh/shiny-rotary-phone/archive/refs/heads/main.tar.gz")')"
"$source/install.sh" --install
```

Run these commands as root (for example, from `sudo -i`). The installer
copies the downloaded source archive into /mnt/etc/nixos before evaluating
the flake. It refuses to copy over a non-empty destination, so an existing
configuration is never silently overwritten. Git is not used: Nix downloads
the repository archive and resolves the flake's locked inputs itself.

For an encrypted Btrfs layout, the sequence is typically:

```sh
cryptsetup open /dev/<root-partition> cryptroot
mount -o subvol=@ /dev/mapper/cryptroot /mnt
mkdir -p /mnt/{boot,home,nix,var/log}
mount -o subvol=@home /dev/mapper/cryptroot /mnt/home
mount -o subvol=@nix /dev/mapper/cryptroot /mnt/nix
mount -o subvol=@log /dev/mapper/cryptroot /mnt/var/log
mount /dev/<efi-partition> /mnt/boot
```

Replace device paths and subvolume names with the actual layout. For a simpler filesystem layout, mount only root and the EFI partition.

The installer generates the hardware configuration from the mounted target, checks that it parses and contains root and `/boot` filesystems, and backs up an existing copy before replacement. It does not create partitions or filesystems, create Btrfs subvolumes, or decide which disk to erase.

## Hardware configuration and privacy

`hosts/workstation/hardware-configuration.nix` is machine-specific. It contains filesystem UUIDs, device paths, and mount topology. Review it before committing: this repository is public, and committing the file publishes those identifiers. The installer does not stage it automatically.

Do not copy this file to another machine. A different host needs its own generated hardware configuration and a review of the host-specific CPU, GPU, display, and peripheral settings.

## Secure Boot

Limine signing is configured, but key creation and firmware enrollment are manual. Keys must be available under `/var/lib/sbctl/keys`; restore them from a backup if the target root filesystem was erased. The installer does not create, enroll, or replace Secure Boot keys.

After installation, verify the actual firmware and signing state:

```sh
sudo sbctl status
sudo sbctl verify
bootctl status
```

Do not treat a successful Nix build as proof that Secure Boot is enabled in firmware.

## Scope

- The profile expects UEFI boot and a FAT32 EFI System Partition mounted at `/boot`.
- Root may use Btrfs, ext4, or XFS; Btrfs snapshot services depend on the detected subvolume layout.
- The installer does not partition, format, unlock, or erase disks.
- A non-NixOS Linux installation cannot activate this NixOS system configuration directly; boot the NixOS installer first.

For filesystem preparation and the NixOS installation process, see the [NixOS manual](https://nixos.org/manual/nixos/stable/#sec-installation).
