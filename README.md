# NixOS workstation

A declarative NixOS and Home Manager configuration for the workstation host.

The repository manages the system, Niri desktop, Noctalia shell, hardware profile, virtualisation, and security settings. Terminal configuration is maintained separately in terminal-dotfiles.

## Structure

- flake.nix, flake.lock — inputs and workstation configuration.
- hosts/workstation/ — machine-specific hardware, displays, and boot settings.
- modules/nixos/ — reusable system modules.
- home/ — Home Manager configuration.
- pkgs/ — locally packaged software.
- scripts/ — maintenance and diagnostic commands.
- docs/ — focused operational notes.

The profile is machine-specific. Review the host configuration before using it elsewhere. See docs/layers.md for dependency order and DPI isolation boundaries.

## Install or update

On an existing NixOS installation:

```sh
git clone https://github.com/Katossh/shiny-rotary-phone.git ~/nixos-config
cd ~/nixos-config
sudo ./install.sh
```

For an existing checkout, pull reviewed changes first:

```sh
git pull --ff-only
sudo ./install.sh
```

The installer refreshes hosts/workstation/hardware-configuration.nix and backs up a changed copy. It does not partition disks, format filesystems, or enroll Secure Boot keys. Read INSTALL.md before a fresh installation.

## Configuration

- Desktop preferences: home/preferences.nix.
- Hardware and peripherals: hosts/workstation/.
- System services and security: modules/nixos/.
- Terminal and shell dotfiles: terminal-dotfiles.

The account name is configured in hosts/workstation/default.nix. Changing it on an installed system is an account migration.

## Maintenance

```sh
nixcfg check
nixcfg switch
nixcfg doctor
nixcfg audit
nixcfg recovery
```

See docs/diagnostics-recovery.md when a generation fails to build or boot.

## Security

Do not commit credentials, VPN profiles, Tor bridge lines, private keys, or other secrets. Review generated hardware configuration before publishing it. Verify Secure Boot enforcement on the running machine with sbctl status and bootctl status.

## CI

GitHub Actions formats and evaluates the flake, runs static checks and targeted tests, and builds selected packages. The full workstation closure build is a separate manual check.