# NixOS workstation

A declarative NixOS and Home Manager configuration for the `workstation` host.

The repository manages the system, Niri desktop, Noctalia shell, hardware profile, virtualisation, and security settings. Terminal configuration is maintained separately in [terminal-dotfiles](https://github.com/Katossh/terminal-dotfiles).

## Structure

- `flake.nix`, `flake.lock` — inputs and workstation configuration.
- `hosts/workstation/` — machine-specific hardware, displays, and boot settings.
- `modules/nixos/` — reusable system modules.
- `home/` — Home Manager configuration.
- `pkgs/` — locally packaged software.
- `scripts/` — maintenance and diagnostic commands.
- `docs/` — focused operational notes.

This is a single-machine profile, not a generic hardware-independent installer. Review the host configuration before using it on another machine.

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

The installer refreshes the machine-specific `hosts/workstation/hardware-configuration.nix` and backs up a changed copy. It does not partition disks, format filesystems, or enroll Secure Boot keys. Read [INSTALL.md](./INSTALL.md) before a fresh installation.

## Configuration

- Personal desktop preferences: [`home/preferences.nix`](./home/preferences.nix).
- Host hardware and peripherals: `hosts/workstation/`.
- System services and security: `modules/nixos/`.
- Terminal, shell, and editor dotfiles: [terminal-dotfiles](https://github.com/Katossh/terminal-dotfiles).

The account name is configured in `hosts/workstation/default.nix`. Changing it on an installed system is an account migration, not a simple configuration edit.

## Maintenance

The `nixcfg` command provides the main maintenance entry points:

```sh
nixcfg check
nixcfg switch
nixcfg doctor
nixcfg audit
nixcfg recovery
```

- `check` evaluates/builds without activating a generation.
- `switch` builds and activates the configuration.
- `doctor`, `audit`, and `recovery` inspect system state; they do not repair everything automatically.

See [diagnostics and recovery](./docs/diagnostics-recovery.md) when a generation fails to build or boot.

## Selected components

- Niri and Noctalia desktop.
- CachyOS Zen 4 kernel.
- Podman-based isolated Arch gaming environment.
- Bubblewrap profiles and AppArmor.
- Tor SOCKS5 service and v2rayN/Xray.
- Hermes Agent and local development tooling.
- Aeri YouTube Music client.

See the relevant files under `modules/`, `home/`, and `docs/` for implementation details. The README intentionally stays at project level; it is not a command-by-command manual.

## Security and machine-specific data

Do not commit credentials, VPN profiles, Tor bridge lines, private keys, or other secrets. The generated hardware configuration contains filesystem UUIDs and storage layout; review it before publishing. Secure Boot signing configuration does not prove that firmware enforcement is enabled—verify the running machine with `sbctl status` and `bootctl status`.

## CI

GitHub Actions formats and evaluates the flake, runs static checks and targeted tests, and builds selected packages. The full workstation system build is a separate, more expensive check. CI never activates a generation on the workstation.
