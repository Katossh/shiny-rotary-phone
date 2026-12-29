# Agent guidance

This repository configures one NixOS machine: `workstation`. Keep changes
understandable, declarative, and limited to the requested task.

## Project boundaries

- `hosts/workstation/` contains host-specific settings. Keep
  `hardware-configuration.nix` untouched unless the task explicitly requires
  changing it; it contains machine-generated storage and device data.
- `modules/nixos/` contains reusable system configuration.
- `home/` contains Home Manager settings for the configured user.
- `terminal-dotfiles` is a separate input and owns terminal packages,
  configuration, and manifests.
- `flake.nix` exposes
  `nixosConfigurations.workstation`. The `starforge.user` option namespace
  is an internal configuration namespace; do not rename it as incidental cleanup.

## Working rules

1. Read the relevant module, its imports, tests, and documentation before
   changing behavior. Trace the option to its owner; do not create competing
   sources of truth.
2. Prefer small, complete changes over broad rewrites. Remove duplication when
   the shared behavior is genuinely identical; do not split files just to
   reduce line counts.
3. Keep NixOS system policy in NixOS modules and user-session settings in Home
   Manager. Do not patch generated files or runtime state instead of changing
   their declarative source.
4. Preserve security boundaries. Do not weaken AppArmor, USBGuard, firewall,
   sandboxing, boot, encryption, or storage policy as a convenience.
5. Never change disk identifiers, mount layout, LUKS settings, Btrfs
   subvolumes, Secure Boot enrollment, or generated hardware configuration as
   collateral cleanup.
6. Do not run `nixos-rebuild switch`, deploy, or otherwise activate changes on
   the live machine unless explicitly asked. Evaluation and building are not
   activation.
7. Keep `flake.lock` unchanged unless dependency updates are part of the task.
   Do not change `system.stateVersion` during routine maintenance.
8. Do not commit secrets, tokens, private keys, passwords, recovery keys, or
   private device identifiers to examples, logs, or documentation.

## Diagnostics and recovery

- Status, health, audit, and doctor commands must be read-only.
- Distinguish `OK`, `WARN`, `ERROR`, `SKIP`, and `UNKNOWN`; missing
  permissions or unavailable tools are not proof of health or failure.
- Check only services and hardware expected by the active configuration.
  An intentionally disabled or absent feature must not be reported as broken.
- Keep output bounded and redact sensitive values. Do not dump full journals,
  environments, command lines, or configuration files when a narrow result is
  sufficient.
- Recovery guidance must match this host's bootloader, encryption, and
  filesystem. A snapshot on the same physical disk is not an independent
  backup. Never automate destructive recovery or cleanup.

## Validation

Use the narrowest relevant checks, then broader repository checks when
feasible. The current CI workflow is the authoritative list of automated
checks. Typical local checks are:

```sh
bash -n install.sh scripts/nixcfg.sh
nix fmt -- $(git ls-files '*.nix' ':!hosts/workstation/hardware-configuration.nix')
nix flake check path:. --no-build --no-update-lock-file --show-trace
nix build path:.#nixosConfigurations.workstation.config.system.build.toplevel --no-link
```

Run the formatter only on files changed by the task; do not reformat unrelated
files. Do not claim a check passed unless it was run and its exit status was
verified. If runtime behavior requires the workstation, state that it remains
unverified.

## Completion

Before finishing, review the complete diff for unintended changes, dangling
references, duplicate ownership, and incomplete work. Update relevant
documentation and tests in the same change. Report exactly what changed,
which checks ran, and what could not be verified. Never present an unfinished
implementation as complete.
