# Diagnostics and recovery

The `nixcfg` commands inspect system state; they do not automatically repair it.

## Commands

| Command | Purpose |
|---|---|
| `nixcfg status` | Hardware, resources, and failed units. |
| `nixcfg doctor` | Required services, desktop session, systemd failures, root capacity, and active profile. |
| `nixcfg boot` | Boot timing, slow units, and critical dependency chain. |
| `nixcfg audit` | Read-only security checks; may request sudo and show the fwupd prompt. |
| `nixcfg recovery` | Available generations and recovery guidance. |
| `nixcfg check` | Formatting, static analysis, flake evaluation, and build; does not activate. |

`doctor` result states: **OK** verified; **WARN** degraded or transitional; **ERROR** required component unavailable; **SKIP** not applicable; **UNKNOWN** could not establish state.

Exit codes: `0` means no required errors (warnings may remain); `1` means a required check failed; `2` means no errors but at least one result is unknown. Read the report rather than relying on the exit code alone.

## Boot analysis

`nixcfg boot` uses `systemd-analyze` and is read-only. Blame durations are not additive because units run in parallel; a slow unit is not necessarily on the critical path. Firmware timing may be unavailable. Compare multiple boots before treating a one-off delay as a regression.

## Recovery

### System boots, but the active generation is broken

```sh
sudo nixos-rebuild switch --rollback
nixcfg doctor
```

### Current generation does not boot

Select an earlier generation in the Limine menu. Once booted, inspect:

```sh
nixcfg doctor
nixcfg recovery
```

Do not delete generations or run garbage collection until a known-good generation is confirmed.

### Build failed before activation

No new generation was activated. Fix the evaluation or build error and rerun validation; rollback is not relevant.

### Restore individual files

```sh
sudo snapper -c root list
sudo snapper -c home list
```

Root snapshots are under `/.snapshots/<number>/snapshot/`; home snapshots are under `/home/.snapshots/<number>/snapshot/`. They share the same NVMe device and are not backups. The separate `/nix` and `/var/log` subvolumes are not included in the root snapshot.

### Machine cannot boot

Boot a NixOS installer ISO and follow the mount guidance in [INSTALL.md](../INSTALL.md). The install path reinstalls the system; it is not a tested chroot-repair procedure.

Do not format partitions, recreate subvolumes, change LUKS keys, regenerate hardware configuration, or enroll Secure Boot keys as generic troubleshooting steps. Preserve known-good boot entries and key material.

## Scope

These commands do not repair services, restore user data, provide off-device backups, or modify Secure Boot, LUKS, partitions, filesystems, or bootloader settings.
