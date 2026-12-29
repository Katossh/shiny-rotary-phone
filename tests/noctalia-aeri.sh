#!/usr/bin/env bash
set -Eeuo pipefail

noctalia_module=${1:?usage: test-noctalia-aeri.sh HOME_NOCTALIA_NIX NOCTALIA_SETTINGS_TOML}
settings=${2:?usage: test-noctalia-aeri.sh HOME_NOCTALIA_NIX NOCTALIA_SETTINGS_TOML}

assert_contains() {
  local file=$1
  local expected=$2
  if ! grep -Fq -- "$expected" "$file"; then
    printf 'Missing expected configuration in %s: %s\n' "$file" "$expected" >&2
    exit 1
  fi
}

assert_absent() {
  local file=$1
  local unexpected=$2
  if grep -Fq -- "$unexpected" "$file"; then
    printf 'Unexpected duplicate configuration in %s: %s\n' "$file" "$unexpected" >&2
    exit 1
  fi
}

# Aeri owns its .desktop entry and icon; Home Manager must not shadow them.
assert_absent "$noctalia_module" 'xdg.desktopEntries.ytm-rs'

# Noctalia's systemd service must scan HM's data home and resolve Aeri's Exec.
assert_contains "$noctalia_module" 'systemd.user.services.noctalia.Service.Environment'
assert_contains "$noctalia_module" '"PATH=${config.home.homeDirectory}/.local/bin:${config.home.profileDirectory}/bin:/run/wrappers/bin:/run/current-system/sw/bin"'
assert_contains "$noctalia_module" '"XDG_DATA_HOME=${config.xdg.dataHome}"'

# Mod+Space should open the full application list, not only recently used apps.
assert_contains "$settings" '[shell.launcher]'
assert_contains "$settings" 'default_view = "all"'

printf 'Noctalia native Aeri integration tests passed.\n'
