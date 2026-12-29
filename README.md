# NixOS workstation

A declarative NixOS and Home Manager configuration for the workstation host.

Manages the system, Niri desktop, Noctalia shell, hardware, virtualisation and security. Terminal configuration lives in [terminal-dotfiles](https://github.com/Katossh/terminal-dotfiles).

## Structure

- [flake.nix](./flake.nix), flake.lock — inputs and host configuration.
- [hosts/workstation](./hosts/workstation/) — machine-specific hardware and displays.
- [modules/nixos](./modules/nixos/) — system modules.
- [home](./home/) — Home Manager configuration.
- [pkgs](./pkgs/) — locally packaged software.
- [scripts](./scripts/) — maintenance and diagnostics.
- [docs](./docs/) — operational notes.

See [system layers](./docs/layers.md) for dependency order and current DPI-isolation limits. This is a single-host profile; review the host configuration before using it elsewhere.

## Install

On an existing NixOS system:

```sh
git clone https://github.com/Katossh/shiny-rotary-phone.git ~/nixos-config
cd ~/nixos-config
sudo ./install.sh
```

For a fresh installation, read [INSTALL.md](./INSTALL.md) first. The installer does not partition disks, format filesystems or enroll Secure Boot keys.

## Maintain

```sh
nixcfg check
nixcfg switch
nixcfg doctor
nixcfg audit
nixcfg recovery
```

See [diagnostics and recovery](./docs/diagnostics-recovery.md) when a generation fails to build or boot.

## Security

Do not commit credentials, VPN profiles, Tor bridge lines or private keys. Review generated hardware configuration before publishing it. Verify Secure Boot on the running machine with `sbctl status` and `bootctl status`.

## CI

GitHub Actions runs formatting, evaluation, static checks and targeted tests. The full workstation closure build is a separate manual check.
