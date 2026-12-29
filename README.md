# NixOS workstation

Declarative NixOS and Home Manager configuration for a single workstation host.

Manages the system, Niri desktop, hardware, security, local workloads and network clients. Terminal configuration lives in [terminal-dotfiles](https://github.com/Katossh/terminal-dotfiles).

## Structure

- [flake.nix](./flake.nix) and [flake.lock](./flake.lock) — inputs and host configuration.
- [hosts/workstation](./hosts/workstation/) — machine-specific hardware and displays.
- [modules/nixos](./modules/nixos/) — system services and reusable NixOS modules.
- [home](./home/) — Home Manager configuration.
- [pkgs](./pkgs/) — locally packaged software.
- [scripts](./scripts/) — maintenance and diagnostics.

This is a single-host profile, not a generic installer. Review the host configuration before using it elsewhere.

## Install

On an existing NixOS system:

```sh
git clone https://github.com/Katossh/shiny-rotary-phone.git ~/nixos-config
cd ~/nixos-config
sudo ./install.sh
```

For a fresh installation, prepare the target filesystems and read [INSTALL.md](./INSTALL.md) first. The installer does not partition disks, format filesystems or enroll Secure Boot keys.

## Maintain

```sh
nixcfg check
nixcfg switch
nixcfg doctor
nixcfg audit
nixcfg recovery
```

## Security

Do not commit credentials, VPN profiles, Tor bridge lines or private keys. Review generated hardware configuration before publishing it. Verify Secure Boot on the running machine with `sbctl status` and `bootctl status`.

## CI

GitHub Actions runs formatting, evaluation, static checks and targeted tests. The full workstation closure build is a separate manual check.
