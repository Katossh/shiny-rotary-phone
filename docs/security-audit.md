# Security audit

Run `nixcfg audit` for read-only checks of Secure Boot, EFI signatures, fwupd/ESP discovery, AppArmor, USBGuard, kernel mitigations, AMD P-State, sysctls, AMD IOMMU, and PCI bindings.

The command does not change firmware, keys, USBGuard rules, AppArmor profiles, kernel parameters, or system configuration. It may request sudo for read-only checks. The fwupd check is skipped when automatic security reporting is configured; otherwise fwupd may show an upload prompt. Decline it if you do not intend to share the report.

## Secure Boot

Review these together:

- `sbctl status` — firmware and enrolled-key state.
- `sbctl verify` — signatures against the local sbctl signing database.
- `bootctl status` — firmware-reported Secure Boot state; independent of the active Limine loader.
- `fwupdmgr security`, `fwupdmgr get-devices` — supported firmware security attributes and device inventory.
- `findmnt`, `lsblk`, and `fwupdtool esp-list --verbose` — ESP mount and discovery.

The workstation's MSI B650M platform is covered by the sbctl FQ0001 advisory. A green Secure Boot status alone does not prove that firmware rejects every untrusted EFI image. Verify the actual firmware execution policy and the current sbctl detection on the machine.

Do not run key enrollment, key reset/rotation, `sbctl sign-all`, or delete/replace `dbx` as part of an audit. Preserve existing Microsoft and firmware-builtin certificates.

## AppArmor

The curl profile is enforced. Most desktop applications remain in complain mode while their real workloads are evaluated. Shared explicit credential-deny rules still block listed credential paths in complain-mode profiles; this is not a general filesystem sandbox.

Inspect:

```sh
sudo aa-status
sudo journalctl -k -b --grep='apparmor="ALLOWED".*denied_mask='
sudo journalctl -k -b --grep='apparmor="DENIED"'
```

Do not promote browser, editor, or network-client profiles wholesale. Review actual events, add the narrowest justified rules, test a temporary generation, and restart the application after activation. The repository remains the source of truth; do not edit generated files under `/etc/apparmor.d`.

## USBGuard

USBGuard currently uses a permissive default-allow policy; it is not an allowlist. Review `usbguard list-devices`, `usbguard list-rules`, and the service journal before considering default-block mode.

Do not enable default blocking until explicit rules cover the keyboard, mouse, internal devices, Bluetooth/Wi-Fi components, audio receivers, storage, and recovery peripherals. An incomplete policy can lock out essential input devices.

## Kernel and IOMMU

The current kernel command line includes `mitigations=off`, `slab_nomerge`, `page_alloc.shuffle=1`, and `randomize_kstack_offset=on`. Disabling CPU mitigations is an intentional performance trade-off that reduces protection against applicable speculative-execution side channels. Review live status under `/sys/devices/system/cpu/vulnerabilities/`.

The profile also disables split-lock throttling. This can allow a local workload to cause system-wide contention. Review kernel taint, Lockdown state, module-signature errors, IOMMU logs, groups, and PCI bindings before changing kernel parameters or device assignments.

Do not add AMD IOMMU or VFIO parameters speculatively, and do not force a Lockdown level without testing the actual module set and retaining a known-good boot generation.

## Follow-up

Share only redacted output from `nixcfg audit`. Machine identifiers, device serials, filesystem UUIDs, and other private details should be removed.

Further changes should be evidence-driven: verify FQ0001 firmware policy, inspect real AppArmor events, build USBGuard rules from the live device inventory, and investigate each kernel taint flag before attempting remediation.
