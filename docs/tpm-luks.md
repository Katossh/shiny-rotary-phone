# TPM-backed LUKS unlocking

The reusable **modules/nixos/tpm-luks.nix** module configures systemd's TPM2
support and a PCR 7 policy for an encrypted root volume. It is opt-in: a host
must import the module and set **security.tpmLuks.enable = true**.

The module does not enroll a TPM key during build or activation. Enrollment
requires an administrator to unlock the existing LUKS volume locally.

## Requirements

- NixOS with systemd 262 or newer, built with TPM2 units.
- A UEFI system with Secure Boot enabled.
- A TPM 2.0 that supports the PolicyAuthorizeNV command required by
  systemd-pcrlock.
- A LUKS2 root volume and systemd-based initrd.
- The EFI System Partition mounted at boot.loader.efi.efiSysMountPoint.

The module is hardware-neutral. It detects the root mapper name from
the root filesystem when it is mounted through /dev/mapper, and it uses the
ESP definition already present in the host's fileSystems configuration. The
encrypted block device is supplied explicitly through security.tpmLuks.device.
That avoids guessing which disk to enroll and avoids depending on generated
hardware-configuration internals.

For the usual single-LUKS-root layout, a host only needs:

~~~nix
security.tpmLuks = {
  enable = true;
  device = "/dev/disk/by-uuid/REPLACE-WITH-THIS-HOSTS-LUKS-UUID";
};
~~~

Set security.tpmLuks.mapperName as well when the root filesystem is behind
LVM, multiple device-mapper layers, or a non-standard mapper name. Set
security.tpmLuks.efiMountPoint when the ESP is not mounted at the configured
EFI system mount point.

Machines without UEFI EFI-variable access, a declared ESP, systemd 262+ TPM2
support, a TPM that supports PolicyAuthorizeNV, or a compatible LUKS2 root
remain on ordinary passphrase boot. Enabling the optional module does not
enroll a TPM key on unsupported machines, and it never removes the passphrase.

## Enable on a host

Import the module and enable it in the host configuration:

~~~nix
{
  imports = [
    ../../modules/nixos/tpm-luks.nix
  ];

  security.tpmLuks.enable = true;
}
~~~

The module defaults to systemd's automatic boot-entry token. On a multi-boot
machine with more than one PCR policy credential, set the token explicitly:

~~~nix
security.tpmLuks.entryToken = "nixos";
~~~

For a non-standard encrypted-root layout, configure the mapper too:

~~~nix
security.tpmLuks = {
  enable = true;
  device = "/dev/disk/by-uuid/REPLACE-WITH-THIS-HOSTS-LUKS-UUID";
  mapperName = "cryptroot";
};
~~~

Never copy another machine's LUKS UUID. The device path must identify the
encrypted partition on the host where the configuration is activated.

## First-time setup

After activating the configuration, boot once using the existing LUKS
passphrase. The systemd services generate the PCR 7 policy and publish its
credential to the EFI System Partition.

Check readiness:

~~~sh
sudo tpm-luks status
~~~

Enroll only when the status reports all of the following:

- Secure Boot is enabled.
- TPM PCR policy support is available.
- LUKS is version 2.
- PCR 7 policy is prepared.
- Initrd credential is present.

Then run:

~~~sh
sudo tpm-luks enroll
~~~

Enter the existing LUKS passphrase when systemd-cryptenroll asks for it.
Enrollment adds a TPM2 token; it does not remove or replace the existing
passphrase. By default, no additional TPM PIN is required. Set
security.tpmLuks.withPin = true to require one.

Reboot and verify that the machine unlocks automatically. Keep the LUKS
passphrase: it remains the recovery method if the TPM is cleared, firmware
Secure Boot policy changes, or the measured state is no longer accepted.

## Recovery and removal

If TPM unlocking fails, enter the existing LUKS passphrase at the initrd
prompt. Once booted, inspect the state:

~~~sh
sudo tpm-luks status
sudo systemctl status systemd-pcrlock-make-policy.service
sudo journalctl -b -u systemd-pcrlock-make-policy.service --no-pager
~~~

To remove TPM2 tokens while retaining passphrases:

~~~sh
sudo tpm-luks disable
~~~

The command requires typing REMOVE-TPM before wiping TPM2 token slots. It
does not wipe ordinary LUKS passphrase slots.

## What is measured

The generic policy locks against PCR 7, the UEFI Secure Boot policy. The
firmware measurements are described by systemd's Secure Boot components and
the generated PCR policy is stored in TPM NV.

The module intentionally does not select PCR 8 or 9. Limine records its
command line, paths, configuration, kernel and initrd using loader-specific
EV_IPL event payloads. systemd-pcrlock 262 does not ship a component
definition that recognises those Limine events. Selecting them with
--strict=yes would therefore prevent policy creation rather than improve
protection.

With Limine Secure Boot, Limine's own checksum verification is an additional
integrity layer for its configuration, kernel and initrd. Other bootloaders
must provide their own appropriate Secure Boot verification of the images
they load; PCR 7 alone does not prove that an arbitrary bootloader validates
the Linux kernel or initrd.

The TPM policy is refreshed by the systemd PCR policy service during boot.
The EFI credential is explicitly loaded into /run/systemd/pcrlock.json by
the initrd service, because Limine does not use systemd-stub to inject
systemd credentials automatically.

## Safety model and limitations

- The module never generates, enrolls, deletes, or replaces Secure Boot keys.
- The module never removes the LUKS passphrase.
- Enrollment is an explicit local action; GitHub builds cannot access a
  physical TPM.
- If the PCR policy cannot be generated, enrollment is refused.
- If the EFI credential is missing or ambiguous, the initrd helper skips
  policy loading and leaves the normal LUKS passphrase path available.
- The feature is optional per host. It cannot make TPM-less, BIOS-only, or
  Secure-Boot-disabled machines perform automatic TPM unlocking.
- systemd-pcrlock is experimental upstream software. Keep an independent
  recovery method and a backup of the LUKS header.
