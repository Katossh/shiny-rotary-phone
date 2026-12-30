{
  config,
  lib,
  pkgs,
  utils,
  ...
}:

let
  cfg = config.security.tpmLuks;

  rootDevice = config.fileSystems."/".device or null;
  rootMapperName =
    if rootDevice != null && lib.hasPrefix "/dev/mapper/" rootDevice then
      lib.removePrefix "/dev/mapper/" rootDevice
    else
      null;
  mapperName = if cfg.mapperName != null then cfg.mapperName else rootMapperName;
  device = cfg.device;
  espMountPoint = cfg.efiMountPoint;
  espFilesystem = config.fileSystems.${espMountPoint} or null;
  initrdEspMountPoint = "/sysroot${espMountPoint}";
  espMountUnit = "${utils.escapeSystemdPath initrdEspMountPoint}.mount";
  efiAvailable = config.boot.loader.efi.canTouchEfiVariables;
  espAvailable = espFilesystem != null && espFilesystem.fsType == "vfat";
  pcrlockConfigured =
    cfg.enable
    && device != null
    && mapperName != null
    && efiAvailable
    && espAvailable
    && config.boot.initrd.enable
    && lib.versionAtLeast config.systemd.package.version "262"
    && (config.systemd.package.withTpm2Units or false)
    && (config.boot.initrd.systemd.package.withTpm2Units or false);

  systemdPcrlock = "${config.systemd.package}/lib/systemd/systemd-pcrlock";
  systemdCryptenroll = "${config.systemd.package}/bin/systemd-cryptenroll";
  pcrlockPolicy = "/var/lib/systemd/pcrlock.json";

  staticMeasurements = pkgs.runCommand "tpm-luks-pcrlock-components" { } ''
    mkdir -p "$out/400-secureboot-separator.pcrlock.d"
    ln -s \
      "${config.systemd.package}/lib/pcrlock.d/400-secureboot-separator.pcrlock.d/300-0x00000000.pcrlock" \
      "$out/400-secureboot-separator.pcrlock.d/300-0x00000000.pcrlock"
  '';

  pcrlockSupported = pkgs.writeShellScript "tpm-luks-pcrlock-supported" ''
    test "$("${systemdPcrlock}" is-supported 2>/dev/null)" = yes
  '';

  entryTokenArgument =
    if cfg.entryToken == null then [ ] else [ "--entry-token=literal:${cfg.entryToken}" ];

  makePolicyArguments = [
    systemdPcrlock
    "make-policy"
    "--components=${staticMeasurements}"
    "--components=/var/lib/pcrlock.d"
    "--policy=${pcrlockPolicy}"
    "--location=770"
    "--strict=yes"
    "--pcr=7"
  ]
  ++ entryTokenArgument;

  loadPolicy = pkgs.writeShellApplication {
    name = "tpm-luks-load-pcrlock";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
      config.boot.initrd.systemd.package
    ];
    text = ''
      set -euo pipefail

      esp=${lib.escapeShellArg initrdEspMountPoint}
      entry_token=${lib.escapeShellArg (if cfg.entryToken == null then "" else cfg.entryToken)}
      credential_dir="$esp/loader/credentials"

      if [[ ! -d "$credential_dir" ]]; then
        printf 'TPM-LUKS: boot credential directory is unavailable; password unlock remains available.\n' >&2
        exit 0
      fi

      if [[ -n "$entry_token" ]]; then
        credential="$credential_dir/pcrlock.$entry_token.cred"
        if [[ ! -r "$credential" ]]; then
          printf 'TPM-LUKS: PCR policy credential is missing; password unlock remains available.\n' >&2
          exit 0
        fi
      else
        shopt -s nullglob
        credentials=("$credential_dir"/pcrlock.*.cred)
        if (( ''${#credentials[@]} != 1 )); then
          printf 'TPM-LUKS: expected exactly one PCR policy credential, found %s; set security.tpmLuks.entryToken to disambiguate. Password unlock remains available.\n' "''${#credentials[@]}" >&2
          exit 0
        fi
        credential="''${credentials[0]}"
      fi

      credential_name="$(basename "$credential" .cred)"
      install -d -m 0700 /run/systemd

      if ! systemd-creds decrypt --allow-null --name="$credential_name" "$credential" /run/systemd/pcrlock.json; then
        rm -f /run/systemd/pcrlock.json
        printf 'TPM-LUKS: could not decrypt the PCR policy credential; password unlock remains available.\n' >&2
        exit 0
      fi

      chmod 0600 /run/systemd/pcrlock.json
    '';
  };

  tpmLuks = pkgs.writeShellApplication {
    name = "tpm-luks";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
      pkgs.gnugrep
      pkgs.jq
      pkgs.cryptsetup
      config.systemd.package
    ];
    text = ''
      set -euo pipefail

      device=${lib.escapeShellArg (if device == null then "" else device)}
      policy=${lib.escapeShellArg pcrlockPolicy}
      credential_dir=${lib.escapeShellArg "${espMountPoint}/loader/credentials"}
      pcrlock=${lib.escapeShellArg systemdPcrlock}
      cryptenroll=${lib.escapeShellArg systemdCryptenroll}
      entry_token=${lib.escapeShellArg (if cfg.entryToken == null then "" else cfg.entryToken)}
      with_pin=${lib.boolToString cfg.withPin}

      usage() {
        cat <<'EOF'
      Usage:
        sudo tpm-luks status    Check TPM, Secure Boot, PCR policy and LUKS token.
        sudo tpm-luks enroll   Add TPM unlocking while keeping the existing LUKS password.
        sudo tpm-luks disable  Remove TPM tokens only; the LUKS password is retained.
      EOF
      }

      die() {
        printf 'tpm-luks: %s\n' "$*" >&2
        exit 1
      }

      require_root() {
        (( EUID == 0 )) || die "Run this command with sudo."
      }

      require_device() {
        [[ -n "$device" && -e "$device" ]] || die "The encrypted root device could not be detected. Configure security.tpmLuks.device."
      }

      luks_is_v2() {
        cryptsetup luksDump "$device" 2>/dev/null | grep -Eq '^Version:[[:space:]]+2$'
      }

      has_tpm_token() {
        cryptsetup luksDump --dump-json-metadata "$device" |
          jq -e 'any(.tokens[]?; .type == "systemd-tpm2")' >/dev/null
      }

      has_pcr7_policy() {
        [[ -s "$policy" ]] &&
          jq -e 'any(.pcrValues[]?; .pcr == 7)' "$policy" >/dev/null
      }

      get_boot_credential() {
        if [[ -n "$entry_token" ]]; then
          printf '%s\\n' "$credential_dir/pcrlock.$entry_token.cred"
          return 0
        fi

        local count matches
        matches="$(find "$credential_dir" -maxdepth 1 -type f -name 'pcrlock.*.cred' -print 2>/dev/null || true)"
        count="$(printf '%s\\n' "$matches" | grep -c . || true)"
        [[ "$count" == 1 ]] || return 1
        printf '%s\\n' "$matches"
      }

      has_boot_credential() {
        local credential credential_name
        credential="$(get_boot_credential)" || return 1
        [[ -r "$credential" ]] || return 1
        credential_name="$(basename "$credential" .cred)"
        systemd-creds decrypt --allow-null --name="$credential_name" "$credential" - |
          jq -e 'any(.pcrValues[]?; .pcr == 7)' >/dev/null
      }

      show_status() {
        printf 'Encrypted root: %s\n' "''${device:-not detected}"

        if [[ -d /sys/firmware/efi/efivars ]]; then
          printf 'Firmware: UEFI\n'
        else
          printf 'Firmware: BIOS/UEFI variables unavailable\n'
        fi

        if bootctl status --no-pager 2>/dev/null | grep -Eq 'Secure Boot:[[:space:]]+enabled'; then
          printf 'Secure Boot: enabled\n'
        else
          printf 'Secure Boot: not confirmed\n'
        fi

        if systemd-cryptenroll --tpm2-device=list 2>/dev/null | grep -q '/dev/tpm'; then
          printf 'TPM: device detected\n'
        else
          printf 'TPM: no usable TPM device detected\n'
        fi

        if "$pcrlock" is-supported 2>/dev/null | grep -qx yes; then
          printf 'TPM PCR policy support: available\n'
        else
          printf 'TPM PCR policy support: unavailable\n'
        fi

        if [[ -n "$device" && -e "$device" ]] && luks_is_v2; then
          printf 'LUKS: version 2\n'
          if has_tpm_token; then
            printf 'TPM token: enrolled\n'
          else
            printf 'TPM token: not enrolled\n'
          fi
        else
          printf 'LUKS: device unavailable or not LUKS2\n'
        fi

        if has_pcr7_policy; then
          printf 'PCR 7 policy: prepared\n'
        else
          printf 'PCR 7 policy: not prepared\n'
        fi

        if systemctl is-active --quiet systemd-pcrlock-make-policy.service; then
          printf 'PCR policy generation: successful this boot\n'
        else
          printf 'PCR policy generation: not successful this boot\n'
        fi

        if has_boot_credential; then
          printf 'Initrd credential: present and decryptable\n'
        else
          printf 'Initrd credential: missing, invalid or ambiguous\n'
        fi
      }

      enroll() {
        require_root
        require_device
        luks_is_v2 || die "The root device is not LUKS2."
        [[ -d /sys/firmware/efi/efivars ]] || die "UEFI variables are unavailable; Secure Boot measured unlocking cannot be prepared."
        bootctl status --no-pager 2>/dev/null | grep -Eq 'Secure Boot:[[:space:]]+enabled' ||
          die "Secure Boot is not confirmed as enabled. No LUKS or TPM changes were made."
        "$pcrlock" is-supported 2>/dev/null | grep -qx yes ||
          die "This TPM does not support systemd-pcrlock. No changes were made."
        systemctl is-active --quiet systemd-pcrlock-make-policy.service ||
          die "The PCR policy was not generated successfully during this boot. Check 'sudo tpm-luks status' and the systemd-pcrlock service journal."
        has_pcr7_policy || die "The PCR 7 policy is not ready. Boot once with the LUKS password, then run 'sudo tpm-luks status' again."
        has_boot_credential || die "The EFI PCR policy credential is missing or invalid. Check the EFI credential directory and security.tpmLuks.entryToken."
        if has_tpm_token; then
          die "A systemd TPM2 token already exists. Inspect it with 'cryptsetup luksDump $device' before changing anything."
        fi

        printf 'Adding a TPM2 token to %s. The existing LUKS password will be retained.\n' "$device"
        if [[ "$with_pin" == true ]]; then
          "$cryptenroll" --tpm2-device=auto --tpm2-with-pin=true --tpm2-pcrlock="$policy" "$device"
        else
          "$cryptenroll" --tpm2-device=auto --tpm2-pcrlock="$policy" "$device"
        fi
        printf '\nTPM enrollment command completed. Verify with: sudo tpm-luks status\n'
      }

      disable() {
        require_root
        require_device
        if ! has_tpm_token; then
          printf 'No systemd TPM2 token is enrolled.\n'
          return 0
        fi
        printf 'First, verify the LUKS recovery passphrase without using TPM tokens.\n'
        cryptsetup open --test-passphrase --disable-external-tokens --type luks2 "$device" ||
          die "The LUKS passphrase did not validate; no TPM token was removed."
        printf 'This removes TPM2 token slots only. The verified LUKS passphrase will remain available.\n'
        read -r -p 'Type REMOVE-TPM to continue: ' confirmation
        [[ "$confirmation" == REMOVE-TPM ]] || die "Cancelled."
        "$cryptenroll" --wipe-slot=tpm2 "$device"
        printf 'TPM2 token slots removed. The LUKS password remains available.\n'
      }

      case "''${1:-status}" in
        status)
          require_root
          show_status
          ;;
        enroll)
          enroll
          ;;
        disable)
          disable
          ;;
        help|-h|--help)
          usage
          ;;
        *)
          usage >&2
          exit 2
          ;;
      esac
    '';
  };
in
{
  options.security.tpmLuks = {
    enable = lib.mkEnableOption "TPM2-backed LUKS root unlocking with systemd-pcrlock";

    device = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/dev/disk/by-uuid/...";
      description = ''
        LUKS2 block device. By default it is detected from the root mapper in
        fileSystems."/".device and boot.initrd.luks.devices.
      '';
    };

    mapperName = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "[A-Za-z0-9_.-]+");
      default = null;
      example = "cryptroot";
      description = "Name of the root LUKS mapper in /dev/mapper.";
    };

    efiMountPoint = lib.mkOption {
      type = lib.types.str;
      default = config.boot.loader.efi.efiSysMountPoint;
      example = "/boot";
      description = "EFI System Partition mount point used for the PCR policy credential.";
    };

    entryToken = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "[A-Za-z0-9._-]+");
      default = null;
      example = "nixos";
      description = ''
        Explicit systemd boot entry token. Leave null to use systemd's automatic
        token and let the initrd accept exactly one PCR credential on the ESP.
        Set this on multi-boot systems with more than one PCR credential.
      '';
    };

    withPin = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Require a user PIN in addition to TPM measurements when enrolling.";
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      environment.systemPackages = [ tpmLuks ];
      system.build.tpmLuksTool = tpmLuks;
    })

    # Machines without an encrypted root, a FAT EFI partition, TPM-enabled
    # systemd, or systemd-pcrlock support retain ordinary passphrase boot.
    (lib.mkIf pcrlockConfigured {
      system.build.tpmLuksInitrdLoader = loadPolicy;

      boot.initrd.systemd.enable = true;
      boot.initrd.systemd.tpm2.enable = true;
      boot.initrd.luks.devices.${mapperName}.crypttabExtraOpts = lib.mkAfter [
        "tpm2-device=auto"
        "tpm2-pcrlock=/run/systemd/pcrlock.json"
      ];

      # Mount the ESP directly in the systemd initrd. This reads the
      # existing filesystem definition but does not mutate fileSystems,
      # avoiding module-system recursion.
      boot.initrd.systemd.mounts = [
        {
          what = espFilesystem.device;
          where = initrdEspMountPoint;
          type = espFilesystem.fsType;
          options = lib.concatStringsSep "," espFilesystem.options;
          wantedBy = [ "cryptsetup-pre.target" ];
        }
      ];

      boot.initrd.systemd.storePaths = [ loadPolicy ];
      boot.initrd.systemd.services.tpm-luks-load-pcrlock = {
        description = "Load the systemd PCR policy credential before unlocking the root volume";
        wantedBy = [ "cryptsetup-pre.target" ];
        before = [ "cryptsetup-pre.target" ];
        requires = [ espMountUnit ];
        after = [ espMountUnit ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${loadPolicy}/bin/tpm-luks-load-pcrlock";
        };
      };

      systemd.tpm2.enable = true;
      systemd.additionalUpstreamSystemUnits = [
        "systemd-pcrlock-make-policy.service"
        "systemd-pcrlock-secureboot-policy.service"
        "systemd-pcrlock-secureboot-authority.service"
      ];

      # Limine/firmware measurements require the Secure Boot separator component.
      environment.etc."pcrlock.d".source = staticMeasurements;

      systemd.services.systemd-pcrlock-secureboot-policy.unitConfig.ConditionSecurity = "uefi-secureboot";
      systemd.services.systemd-pcrlock-secureboot-authority.unitConfig.ConditionSecurity =
        "uefi-secureboot";

      systemd.targets.sysinit.wants = [
        "systemd-pcrlock-secureboot-policy.service"
        "systemd-pcrlock-secureboot-authority.service"
      ];

      systemd.services.systemd-pcrlock-make-policy = {
        wantedBy = [ "sysinit.target" ];
        after = [
          "local-fs.target"
          "systemd-pcrlock-secureboot-policy.service"
          "systemd-pcrlock-secureboot-authority.service"
        ];
        environment.SYSTEMD_ESP_PATH = espMountPoint;
        unitConfig.ConditionSecurity = "uefi-secureboot";
        serviceConfig = {
          ExecCondition = "${pcrlockSupported}";
          ExecStart = [
            ""
            (lib.escapeShellArgs makePolicyArguments)
          ];
        };
      };
    })
  ];
}
