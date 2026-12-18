# Claude Desktop and Claude Code

The workstation has two Claude interfaces, serving different workflows:

- `claude-code` from Nixpkgs is the terminal CLI. Run `claude` from a shell.
- **Claude Desktop** is the graphical application. Its **Code** tab runs Claude Code in a desktop harness with visual diff review and multiple sessions. Launch it from the Niri application launcher or with `claude-desktop`.

Anthropic's Linux desktop release is currently a beta. Anthropic documents Ubuntu 22.04+ and Debian 12+ on x86-64 and ARM64, rather than NixOS. This configuration therefore uses a community Nix flake to repackage Anthropic's official Linux `.deb` for NixOS. The repackager pins the archive hash from Anthropic's PGP-signed APT metadata and publishes binary-cache builds; its own Nixpkgs input is deliberately kept separate from this workstation's Nixpkgs input so those builds remain reusable.

The local Code tab downloads its own generic Linux agent executable at runtime. NixOS normally cannot execute arbitrary binaries built for a conventional FHS layout, so the workstation enables `programs.nix-ld` for the runtime. This is separate from the Nixpkgs `claude-code` package, which remains installed for terminal use.

The package includes the Cowork application assets, but the workstation does not enable Cowork's system integration in this change. Cowork requires additional KVM/vhost-vsock device access, firmware and `virtiofsd` paths, plus membership in the `kvm` group. Those privileges are intentionally not granted just to enable the Code tab.

Known Linux-beta limitations from Anthropic include unavailable Computer Use and dictation. Quick Entry on native Wayland depends on desktop Global Shortcuts portal support. Claude Code access in Desktop requires an eligible paid Claude plan; the exact features depend on the plan.

## Updating

The package version and its Nixpkgs build environment are pinned in `flake.lock`. Updating the `claude-desktop` flake input with `nix flake update claude-desktop` advances the repackaging revision; the repackager checks Anthropic's signed APT repository for new app versions. Then rebuild the workstation with `sudo ./install.sh --switch`.

## Sources

- [Anthropic: Install Claude Desktop](https://support.claude.com/en/articles/10065433-install-claude-desktop)
- [Anthropic: Claude Desktop Linux beta announcement](https://claude.com/changelog/claude-desktop-linux-beta)
- [NixOS packaging and provenance](https://github.com/danielbodart/claude-desktop)
