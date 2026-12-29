#!/usr/bin/env bash
set -Eeuo pipefail

readonly REPOSITORY_URL="https://github.com/Katossh/shiny-rotary-phone.git"
readonly HOST_NAME="workstation"
readonly INSTALL_ROOT="/mnt"
readonly INSTALL_REPO="/mnt/etc/nixos"

MODE="auto"
ASSUME_YES="false"
SCRIPT_DIR=""
REPO_DIR=""

log() { printf '\n[nixcfg] %s\n' "$*"; }
warn() { printf '\n[nixcfg] WARNING: %s\n' "$*" >&2; }
die() { printf '\n[nixcfg] ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'USAGE'
Usage: ./install.sh [--switch | --test | --install] [--yes]

Modes:
  --switch   Build and activate the workstation profile, making it the default generation.
  --test     Build and activate the workstation profile temporarily without changing the
             default boot generation.
  --install  Install the workstation profile into an already mounted /mnt from a NixOS
             installer environment. This mode never partitions or formats disks.
  --yes      Skip interactive confirmation prompts.
  --help     Show this help.

Fresh installation from the official NixOS ISO:
  1. Mount the root filesystem at /mnt (Btrfs, ext4, or XFS).
  2. Mount the EFI System Partition (FAT32) at /mnt/boot.
  3. Mount any separate filesystems/subvolumes at their final paths.
  4. As root, fetch the source without Git:
       source="$(nix --extra-experimental-features nix-command eval --raw --impure \
         --expr '(builtins.fetchTarball "https://github.com/Katossh/shiny-rotary-phone/archive/refs/heads/main.tar.gz")')"
       "$source/install.sh" --install
     The installer copies the source to /mnt/etc/nixos before evaluating it.

With no mode specified, the script selects --install when it is run from
/mnt/etc/nixos; otherwise it selects --switch. The installer refreshes
hosts/workstation/hardware-configuration.nix on every run. On an existing
system it copies /etc/nixos/hardware-configuration.nix when available, falling
back to nixos-generate-config; a fresh installation generates from the mounted
target under /mnt. It validates the replacement and backs up any changed
repository copy before overwriting it. The file is Git-trackable; review it
before committing because it contains machine-specific device paths and
filesystem UUIDs. The installer never partitions, formats, creates subvolumes,
or alters LUKS keys.
USAGE
}

require_root() {
  [[ "$EUID" -eq 0 ]] || die "Run this script as root (for example: sudo ./install.sh)."
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || die "Required command not found: $1"
}

require_nixos() {
  [[ -r /etc/os-release ]] || die "Cannot identify the running operating system."
  # shellcheck disable=SC1091
  . /etc/os-release
  [[ "$ID" == "nixos" ]] || die "This script must run from NixOS or the official NixOS installer environment."
}

resolve_repository() {
  [[ -f "$SCRIPT_DIR/flake.nix" && -f "$SCRIPT_DIR/flake.lock" ]] \
    || die "The source directory must contain flake.nix and flake.lock."

  # A source archive is sufficient: Nix fetches locked flake inputs itself.
  # Git is deliberately not required by the installer or the NixOS ISO.
  REPO_DIR="$SCRIPT_DIR"
}

prepare_install_repository() {
  [[ "$MODE" == "install" ]] || return 0
  [[ "$REPO_DIR" == "$INSTALL_REPO" ]] && return 0

  require_command mkdir
  require_command cp
  require_command ls
  mkdir -p "$INSTALL_REPO"

  if [[ -n "$(ls -A -- "$INSTALL_REPO")" ]]; then
    die "$INSTALL_REPO is not empty. Refusing to overwrite an existing configuration; run the installer from that directory or move its contents aside first."
  fi

  cp -a -- "$REPO_DIR/." "$INSTALL_REPO/" \
    || die "Could not copy the configuration source to $INSTALL_REPO."
  REPO_DIR="$INSTALL_REPO"
  log "Copied the Git-independent source archive to $REPO_DIR."
}

configure_nix() {
  require_command nix
  local nix_config
  nix_config="${NIX_CONFIG:-}"
  nix_config+=$'\n'"experimental-features = nix-command flakes"
  nix_config+=$'\n'"accept-flake-config = true"
  export NIX_CONFIG="$nix_config"
}

get_workstation_username() {
  local username
  username="$(nix eval --raw "path:$REPO_DIR#nixosConfigurations.$HOST_NAME.config.starforge.user.username")" \
    || die "Could not evaluate starforge.user.username for the workstation profile."
  [[ "$username" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] \
    || die "The evaluated workstation username is not a supported login name."
  printf '%s\n' "$username"
}

# Home Manager creates links as the target user. Check only the parent
# directories of files declared by the evaluated Home Manager profile, so a
# foreign-owned directory elsewhere in the home does not cause a false alarm.
check_home_manager_target_permissions() {
  local username="$1"
  local home_dir="/home/$username"
  local managed_paths relative_path parent owner_uid owner_gid mode group

  require_command runuser
  require_command stat

  [[ -d "$home_dir" ]] || die "The configured Home Manager home directory does not exist: $home_dir"

  managed_paths="$(
    nix eval --raw \
      "path:$REPO_DIR#nixosConfigurations.$HOST_NAME.config.home-manager.users.\"$username\".home.file" \
      --apply '
        files:
        builtins.concatStringsSep "\n" (
          map (file: file.target)
            (builtins.filter (file: file.enable) (builtins.attrValues files))
        )
      '
  )" || die "Could not enumerate the Home Manager-managed targets for $username."

  [[ -n "$managed_paths" ]] || return 0

  while IFS= read -r relative_path; do
    [[ -n "$relative_path" ]] || continue
    case "$relative_path" in
      /*|..|../*|*/../*|*/..)
        die "Home Manager returned an unexpected non-relative target path: $relative_path"
        ;;
    esac

    parent="$(dirname -- "$home_dir/$relative_path")"
    while [[ "$parent" == "$home_dir/"* ]]; do
      if [[ -d "$parent" ]] && ! runuser -u "$username" -- test -w "$parent" -a -x "$parent"; then
        read -r owner_uid owner_gid mode < <(stat -c '%u %g %a' -- "$parent")
        group="$(id -gn "$username")"
        die "Home Manager cannot write to $parent (owner UID:GID $owner_uid:$owner_gid, mode $mode). Restore ownership of this directory only with: sudo chown '$username:$group' '$parent'. Do not use recursive chown. If ownership changes again, inspect rootless Podman bind mounts for the ':U' option."
      fi
      parent="$(dirname -- "$parent")"
    done
  done <<< "$managed_paths"
}

check_mount_type() {
  local target="$1"
  local expected_fs="$2"
  local actual_fs

  mountpoint -q "$target" || die "Required filesystem is not mounted at $target."
  actual_fs="$(findmnt -n -o FSTYPE --target "$target")"
  [[ "$actual_fs" == "$expected_fs" ]] \
    || die "Expected $target to use $expected_fs, found $actual_fs."
}

check_supported_root_fs() {
  local target="$1"
  local actual_fs

  mountpoint -q "$target" || die "Root filesystem is not mounted at $target."
  actual_fs="$(findmnt -n -o FSTYPE --target "$target")"
  case "$actual_fs" in
    btrfs|ext4|xfs) ;;
    *) die "Unsupported root filesystem at $target: $actual_fs. Supported types: btrfs, ext4, xfs." ;;
  esac
  printf '%s\n' "$actual_fs"
}

check_repository_profile() {
  [[ -f "$REPO_DIR/hosts/workstation/default.nix" ]] \
    || die "Missing host profile: $REPO_DIR/hosts/workstation/default.nix"
  [[ -f "$REPO_DIR/modules/nixos/boot.nix" ]] \
    || die "Missing boot module: $REPO_DIR/modules/nixos/boot.nix"
}

check_target_layout() {
  local root_fs

  require_command mountpoint
  require_command findmnt

  root_fs="$(check_supported_root_fs "$INSTALL_ROOT")"
  check_mount_type "$INSTALL_ROOT/boot" "vfat"

  [[ -d /sys/firmware/efi/efivars ]] \
    || die "This host profile requires UEFI. Boot the NixOS installer in UEFI mode."

  log "Detected target root: $(findmnt -n -o SOURCE --target "$INSTALL_ROOT") ($root_fs)"
  log "Detected EFI filesystem: $(findmnt -n -o SOURCE --target "$INSTALL_ROOT/boot")"
  if [[ "$root_fs" == "btrfs" ]]; then
    log "Detected Btrfs root: $(findmnt -n -o FSROOT --target "$INSTALL_ROOT")"
  fi
}

validate_hardware_configuration() {
  local hardware_file="$1"

  if ! grep -Fq 'fileSystems."/"' "$hardware_file"; then
    warn "Hardware configuration does not contain the root filesystem."
    return 1
  fi

  if ! grep -Fq 'fileSystems."/boot"' "$hardware_file"; then
    warn "Hardware configuration does not contain the /boot filesystem."
    return 1
  fi

  if ! nix-instantiate --parse "$hardware_file" >/dev/null; then
    warn "Hardware configuration is not valid Nix syntax: $hardware_file"
    return 1
  fi
}

sync_hardware_configuration() {
  local hardware_file="$REPO_DIR/hosts/workstation/hardware-configuration.nix"
  local hardware_dir source temp backup timestamp suffix owner group mode

  require_command grep
  require_command nix-instantiate
  require_command nixos-generate-config
  require_command cp
  require_command cmp
  require_command stat
  require_command chown
  require_command chmod
  require_command mv

  hardware_dir="$(dirname -- "$hardware_file")"
  mkdir -p "$hardware_dir"
  temp="$(mktemp "$hardware_dir/.hardware-configuration.nix.XXXXXX")" \
    || die "Could not create a temporary hardware-configuration file."

  if [[ "$MODE" == "install" ]]; then
    source="the mounted target at $INSTALL_ROOT"
    if ! nixos-generate-config --root "$INSTALL_ROOT" --show-hardware-config > "$temp"; then
      rm -f -- "$temp"
      die "Could not generate hardware configuration from the mounted target."
    fi
  elif [[ -r /etc/nixos/hardware-configuration.nix ]]; then
    source="/etc/nixos/hardware-configuration.nix"
    if ! cat -- "$source" > "$temp"; then
      rm -f -- "$temp"
      die "Could not read the current machine hardware configuration from $source."
    fi
  else
    source="nixos-generate-config on the running system"
    if ! nixos-generate-config --show-hardware-config > "$temp"; then
      rm -f -- "$temp"
      die "Could not generate hardware configuration from the running system."
    fi
  fi

  if ! validate_hardware_configuration "$temp"; then
    rm -f -- "$temp"
    die "The refreshed hardware configuration is invalid. The existing repository file was left untouched."
  fi

  if [[ -L "$hardware_file" ]]; then
    rm -f -- "$temp"
    die "Refusing to replace a symlink at $hardware_file. Resolve it explicitly first."
  fi

  if [[ -e "$hardware_file" && ! -f "$hardware_file" ]]; then
    rm -f -- "$temp"
    die "Refusing to replace a non-regular file at $hardware_file."
  fi

  if [[ -f "$hardware_file" ]] && cmp -s -- "$temp" "$hardware_file"; then
    rm -f -- "$temp"
    log "Hardware configuration is already up to date; no backup or replacement was needed."
    return 0
  fi

  if [[ -e "$hardware_file" ]]; then
    backup="${hardware_file}.bak"
    if [[ -e "$backup" || -L "$backup" ]]; then
      timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
      backup="${hardware_file}.${timestamp}.bak"
      suffix=1
      while [[ -e "$backup" || -L "$backup" ]]; do
        backup="${hardware_file}.${timestamp}.${suffix}.bak"
        suffix=$((suffix + 1))
      done
    fi

    if ! cp -a -- "$hardware_file" "$backup"; then
      rm -f -- "$temp"
      die "Could not back up the existing hardware configuration; it was not replaced."
    fi

    read -r owner group mode < <(stat -c '%u %g %a' -- "$hardware_file")
    if ! chown "$owner:$group" "$temp" || ! chmod "$mode" "$temp"; then
      rm -f -- "$temp"
      die "Could not preserve ownership and permissions on the refreshed hardware configuration."
    fi
    log "Backed up the previous hardware configuration to $backup."
  else
    chmod 0644 "$temp"
    if [[ "${SUDO_UID:-}" =~ ^[0-9]+$ && "${SUDO_GID:-}" =~ ^[0-9]+$ ]]; then
      chown "$SUDO_UID:$SUDO_GID" "$temp"
    fi
  fi

  if ! mv -f -- "$temp" "$hardware_file"; then
    rm -f -- "$temp"
    die "Could not install the refreshed hardware configuration."
  fi

  log "Updated $hardware_file from $source."
  log "The file is no longer Git-ignored and can be tracked with git add."
}
check_secure_boot_keys() {
  if grep -Eq 'secureBoot\.enable[[:space:]]*=[[:space:]]*true' "$REPO_DIR/modules/nixos/boot.nix"; then
    if [[ ! -d "$INSTALL_ROOT/var/lib/sbctl/keys" ]]; then
      warn "Limine Secure Boot signing is enabled, but no sbctl keys were found at $INSTALL_ROOT/var/lib/sbctl/keys."
      warn "Restore your existing /var/lib/sbctl directory before installation, or temporarily disable boot.loader.limine.secureBoot.enable in modules/nixos/boot.nix."
      warn "The firmware being set to 'Secure Boot: Disabled' does not recreate or back up the signing keys."
    fi
  fi
}

# Provision the private NvChad config after Home Manager has activated.
# The normal Home Manager activation is non-interactive and intentionally skips
# a missing private checkout. Run dots as the configured user here so GitHub
# credentials and the user's Git config are available, without running Git as
# root or making a failed private clone roll back a successful NixOS switch.
provision_nvchad_config() {
  local username="$1"
  local home_dir="/home/$username"
  local dots_source bash_path env_path user_path

  require_command runuser
  require_command bash
  require_command env

  if [[ ! -d "$home_dir" ]]; then
    warn "Cannot provision NvChad because the configured home directory is missing: $home_dir"
    return 0
  fi

  dots_source="$(
    nix eval --raw --impure --expr \
      "toString (builtins.getFlake \"path://$REPO_DIR\").inputs.terminal-dotfiles.outPath" \
      2>/dev/null
  )" || {
    warn "Could not resolve the flake-pinned terminal-dotfiles source; skipping NvChad provisioning."
    return 0
  }

  [[ "$dots_source" == /nix/store/* && -x "$dots_source/bin/dots" ]] || {
    warn "The pinned terminal-dotfiles installer was not found at the evaluated source path; skipping NvChad provisioning."
    return 0
  }

  bash_path="$(command -v bash)"
  env_path="$(command -v env)"
  user_path="/run/current-system/sw/bin:/etc/profiles/per-user/$username/bin:$home_dir/.nix-profile/bin:/nix/var/nix/profiles/default/bin"

  log "Provisioning NvChad as '$username' using that account's existing GitHub credentials."
  if ! runuser -u "$username" -- "$env_path" \
      -u DOTS_SKIP_DOWNLOADS \
      "HOME=$home_dir" \
      "XDG_CONFIG_HOME=$home_dir/.config" \
      "XDG_DATA_HOME=$home_dir/.local/share" \
      "PATH=$user_path" \
      "DOTS_NVIM_ALLOW_NONINTERACTIVE=1" \
      "DOTS_GIT_CLONE_RETRIES=5" \
      "$bash_path" "$dots_source/bin/dots" install --no-packages --yes; then
    warn "NvChad provisioning did not complete. Check that '$username' can access https://github.com/Katossh/Neovim.git, then run 'dots install --no-packages' as that user."
    return 0
  fi

  if [[ -f "$home_dir/.config/nvim/init.lua" && -f "$home_dir/.config/nvim/lua/chadrc.lua" ]]; then
    log "NvChad configuration is installed at $home_dir/.config/nvim."
  else
    warn "The dots installer completed, but the expected NvChad entry files are missing from $home_dir/.config/nvim."
  fi
}

confirm() {
  local message="$1"
  local answer

  if [[ "$ASSUME_YES" == "true" ]]; then return 0; fi

  [[ -r /dev/tty ]] || die "No interactive terminal is available. Re-run with --yes after reviewing the operation."
  printf '\n%s [y/N] ' "$message" > /dev/tty
  IFS= read -r answer < /dev/tty || die "Could not read confirmation."
  [[ "$answer" == "y" || "$answer" == "Y" || "$answer" == "yes" || "$answer" == "YES" ]] \
    || die "Cancelled. No changes were made."
}

run_switch() {
  local username

  require_nixos
  require_command nixos-rebuild
  check_repository_profile
  require_command mountpoint
  require_command findmnt

  check_supported_root_fs "/"
  check_mount_type "/boot" "vfat"
  sync_hardware_configuration

  username="$(get_workstation_username)"
  check_home_manager_target_permissions "$username"

  log "Target profile: $HOST_NAME"
  log "Repository: $REPO_DIR"
  log "Mode: $MODE"
  if [[ "$MODE" == "test" ]]; then
    confirm "Build and temporarily activate the workstation profile? The default boot generation will not be changed."
  else
    confirm "Build and activate the workstation profile as the default system generation?"
  fi

  # nixos-rebuild builds the complete toplevel before activating it. A failed
  # evaluation or build therefore leaves the currently active generation intact.
  nixos-rebuild "$MODE" --flake "path:$REPO_DIR#$HOST_NAME" --show-trace --fallback

  log "NixOS $MODE completed."
  provision_nvchad_config "$username"
  if [[ "$MODE" == "test" ]]; then
    log "This is a temporary activation. Use ./install.sh --switch after testing to make it the boot default."
  fi
}

run_install() {
  local username

  require_nixos
  require_command nixos-install
  require_command nixos-enter
  check_repository_profile
  check_target_layout

  [[ "$REPO_DIR" == "$INSTALL_REPO" ]] \
    || die "For a fresh install, clone this repository to $INSTALL_REPO and run the script from there."

  # Generate hardware details from the mounted target. Existing destination
  # content is backed up before a validated replacement is installed.
  sync_hardware_configuration
  username="$(get_workstation_username)"
  check_secure_boot_keys

  log "Target root: $INSTALL_ROOT"
  log "Repository: $REPO_DIR"
  warn "This installs only to the existing mounted filesystems. It does not partition, format, create Btrfs subvolumes, change LUKS keys, or enroll Secure Boot keys."
  confirm "Install the workstation profile to $INSTALL_ROOT using the detected filesystem layout?"

  nixos-install --root "$INSTALL_ROOT" --flake "path:$REPO_DIR#$HOST_NAME"

  log "Set a password for the declared '$username' account before rebooting."
  nixos-enter --root "$INSTALL_ROOT" -c "passwd $username"

  log "After the first boot, run ./install.sh --switch from the installed system. It will provision the private NvChad configuration using the configured user's Git credentials."
  log "Installation completed. Review the installer output, then reboot when ready."
}

main() {
  local arg
  SCRIPT_DIR="$(cd -- "$(dirname -- "$0")" && pwd -P)"

  while (($#)); do
    arg="$1"
    shift
    case "$arg" in
      --switch)
        [[ "$MODE" == "auto" ]] || die "Choose only one mode."
        MODE="switch"
        ;;
      --test)
        [[ "$MODE" == "auto" ]] || die "Choose only one mode."
        MODE="test"
        ;;
      --install)
        [[ "$MODE" == "auto" ]] || die "Choose only one mode."
        MODE="install"
        ;;
      --yes)
        ASSUME_YES="true"
        ;;
      --help|-h)
        usage
        return 0
        ;;
      *)
        die "Unknown argument: $arg. Use --help for usage."
        ;;
    esac
  done

  require_root
  resolve_repository

  if [[ "$MODE" == "auto" ]]; then
    if [[ "$REPO_DIR" == "$INSTALL_REPO" ]]; then
      MODE="install"
    else
      MODE="switch"
    fi
  fi

  prepare_install_repository
  configure_nix

  if [[ "$MODE" == "install" ]]; then
    run_install
  else
    run_switch
  fi
}

main "$@"
