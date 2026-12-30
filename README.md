# NixOS workstation

A declarative NixOS and Home Manager configuration for the workstation host.

Manages the system, Niri desktop, Noctalia shell, hardware, virtualisation and security. Terminal configuration is maintained separately in [terminal-dotfiles](https://github.com/Katossh/terminal-dotfiles).

## Structure

- [flake.nix](./flake.nix), flake.lock — inputs and host configuration.
- [hosts/workstation](./hosts/workstation/) — machine-specific hardware and displays.
- [modules/nixos](./modules/nixos/) — reusable system modules.
- [home](./home/) — Home Manager configuration.
- [pkgs](./pkgs/) — locally packaged software.
- [scripts](./scripts/) — maintenance and diagnostics.

This is a single-machine profile, not a generic hardware-independent installer. Review the host configuration before using it on another machine.

## Install

On an existing NixOS installation:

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

## Security

Do not commit credentials, VPN profiles, Tor bridge lines or private keys. Review generated hardware configuration before publishing it. Verify Secure Boot on the running machine with `sbctl status` and `bootctl status`.

The optional, reusable [TPM-backed LUKS module](./docs/tpm-luks.md) provides measured PCR 7 unlocking on compatible UEFI/Secure Boot systems. It keeps the existing LUKS passphrase as recovery and exposes `sudo tpm-luks status`, `sudo tpm-luks enroll`, and `sudo tpm-luks disable`. TPM enrollment is deliberately a local, explicit action; it is never performed by a Nix build or GitHub Actions.

## CI

GitHub Actions runs formatting, evaluation, static checks and targeted tests. The full workstation closure build is a separate manual check.
