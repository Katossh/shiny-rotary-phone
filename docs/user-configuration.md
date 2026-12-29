# User configuration

The repository currently defines one host: `workstation`. Change personal preferences in `home/preferences.nix`; change machine-specific settings under `hosts/workstation/`.

## Ownership

| Area | Source of truth |
|---|---|
| System services and security | `modules/nixos/` |
| Hardware, boot, display topology | `hosts/workstation/` |
| Desktop preferences | `home/preferences.nix` |
| Noctalia settings | `home/noctalia/settings.toml` and `home/noctalia.nix` |
| Niri rules and keybindings | `home/niri.nix` |
| Terminal and shell dotfiles | [terminal-dotfiles](https://github.com/Katossh/terminal-dotfiles) |

Avoid editing generated files under `~/.config`; change their declarative source instead.

## Account

The login name is set once in `hosts/workstation/default.nix`:

```nix
starforge.user.username = "katossh";
```

It controls the NixOS user, Home Manager user, home directory, and libvirt authorization. Changing it on an installed system does not rename the existing account or migrate files. Treat that as a separate account migration.

## Desktop preferences

The typed options in `home/preferences.nix` cover:

| Option | Default |
|---|---|
| `starforge.user.appearance.themeMode` | `"dark"` |
| `starforge.user.appearance.paletteSource` | `"community"` |
| `starforge.user.appearance.palette` | `"Catppuccin"` |
| `starforge.user.appearance.communityPalette` | `"Catppuccin Frappe Peach"` |
| `starforge.user.appearance.fontFamily` | `"Inter"` |
| `starforge.user.desktop.niri.keyboardLayout` | `"us,ru"` |
| `starforge.user.desktop.niri.keyboardLayoutOptions` | `"grp:alt_shift_toggle"` |
| `starforge.user.desktop.niri.gaps` | `8` |
| `starforge.user.desktop.monitors` | `{}` |
| `starforge.user.hardware.deepcoolDigital.enable` | `false` |

Palette source accepts `builtin`, `community`, or `wallpaper`; theme mode accepts `dark`, `light`, or `auto`. Monitor entries are keyed by the connector name reported by `niri msg outputs`.

Noctalia's curated settings live in `home/noctalia/settings.toml`. Wallpaper files are user-provided under `~/Pictures/Wallpapers`; they are not stored in this repository. Noctalia's location service derives an approximate location from the public IP when automatic location is enabled.

## Hermes Agent

Home Manager installs the Hermes CLI and Desktop application, but does not own `~/.hermes` runtime configuration or start the gateway. Hermes manages its own settings, credentials, sessions, and memory. Use `hermes config` for runtime changes; update the pinned flake input to update the installed application.

If migrating from the previous Home Manager-managed configuration, remove its stale marker once:

```sh
rm -f ~/.hermes/.managed
```

## v2rayN and Xray

The v2rayN GUI and pinned Xray core are installed system-wide. Home Manager provides the Xray lookup symlink and routing import file.

- Local SOCKS5 inbound: `127.0.0.1:10808`.
- `all_proxy` and `ALL_PROXY` use `socks5h://127.0.0.1:10808`.
- Localhost addresses are excluded through `no_proxy`.
- The optional Russia-direct routing profile is stored in `~/.config/v2rayN/routing-ru.json`; run `v2rayn-ru-routing` to copy it for import in v2rayN.
- TUN is an explicit v2rayN runtime setting. The NixOS module only provides the kernel TUN device.

This is application-level proxy configuration, not transparent routing. Applications that ignore proxy settings can connect directly unless TUN is enabled.

## Noctalia and Niri

Edit Noctalia settings in `home/noctalia/settings.toml` and Niri configuration in `home/niri.nix`. Workspace rules, keybindings, and layout behavior are defined there; avoid editing generated session files.

## Hardware and kernel

- Host-specific device rules belong in `hosts/workstation/hardware.nix`.
- Display connector modes and positions belong in `hosts/workstation/displays.nix`.
- Common hardware support belongs in `modules/nixos/hardware.nix`.
- Filesystem and Btrfs policy belongs in `modules/nixos/storage.nix`.
- Kernel selection and boot settings belong in `modules/nixos/boot.nix`.

Do not copy hardware identifiers or filesystem settings from this host to another machine. The generated `hardware-configuration.nix` is refreshed by the installer and should be reviewed separately.

## Applying changes

From the repository root:

```sh
nixcfg check
nixcfg switch
```

Use `nixcfg check` before activation. For boot failures and recovery procedures, see [diagnostics and recovery](./diagnostics-recovery.md).
