#!/usr/bin/env bash
set -Eeuo pipefail

config=${1:?usage: test-niri-keybindings.sh PATH_TO_NIRI_CONFIG}

assert_contains() {
  local expected=$1
  if ! grep -Fq -- "$expected" "$config"; then
    printf 'Missing Niri binding: %s\n' "$expected" >&2
    exit 1
  fi
}

assert_absent() {
  local unexpected=$1
  if grep -Fq -- "$unexpected" "$config"; then
    printf 'Unexpected Niri binding remains: %s\n' "$unexpected" >&2
    exit 1
  fi
}

# Mod is the focus layer. Horizontal navigation goes through the row-aware helper.
assert_contains '"Mod+K"."focus-window-up" = { };'
assert_contains '"Mod+J"."focus-window-down" = { };'

assert_spawn_binding() {
  local key=$1
  local direction=$2
  local block
  block=$(grep -A8 -F "\"$key\" = {" "$config")
  if [[ "$block" != *niri-focus-adjacent-window* || "$block" != *"\"$direction\""* ]]; then
    printf 'Expected %s to spawn niri-focus-adjacent-window %s.\n' "$key" "$direction" >&2
    exit 1
  fi
}

assert_spawn_binding 'Mod+H' left
assert_spawn_binding 'Mod+L' right
assert_spawn_binding 'Mod+Left' left
assert_spawn_binding 'Mod+Right' right

# Ctrl+Mod is the movement layer.
assert_contains '"Mod+Ctrl+H"."move-column-left" = { };'
assert_contains '"Mod+Ctrl+L"."move-column-right" = { };'

assert_workspace_move_binding() {
  local key=$1
  local direction=$2
  local block
  block=$(grep -A8 -F "\"$key\" = {" "$config")
  if [[ "$block" != *niri-move-window-workspace* || "$block" != *'"window"'* || "$block" != *"\"$direction\""* ]]; then
    printf 'Expected %s to move the focused window to the %s workspace.\n' "$key" "$direction" >&2
    exit 1
  fi
}

assert_workspace_move_binding 'Mod+Ctrl+K' previous
assert_workspace_move_binding 'Mod+Ctrl+J' next

# Arrow-key variants remain available for vertical reordering inside the column.
grep -A5 -F '"Mod+Ctrl+Up" = {' "$config" | grep -Fq '"move-window-up" = { };'
grep -A5 -F '"Mod+Ctrl+Down" = {' "$config" | grep -Fq '"move-window-down" = { };'

# Alt+Mod is the workspace-navigation layer.
assert_contains '"Mod+Alt+K"."focus-workspace-up" = { };'
assert_contains '"Mod+Alt+J"."focus-workspace-down" = { };'

# Guard against the previous accidental overlap between layers.
assert_absent '"Mod+J"."focus-workspace-down" = { };'
assert_absent '"Mod+K"."focus-workspace-up" = { };'
assert_absent '"Mod+Alt+K"."focus-window-up" = { };'
assert_absent '"Mod+Alt+J"."focus-window-down" = { };'

# Five base workspaces are persistent; Niri creates the next one dynamically.
for workspace in 1 2 3 4 5; do
  assert_contains "{ workspace._args = [ \"$workspace\" ]; }"
done
assert_absent '{ workspace._args = [ "6" ]; }'
assert_contains '"open-on-workspace" = "5";'

# Aeri reports the legacy ytm-rs app ID on Linux and must open on workspace 5.
aeri_rule=$(grep -A5 -F 'match._props."app-id" = "^ytm-rs$";' "$config" || true)
if [[ "$aeri_rule" != *'"open-on-workspace" = "5";'* ]]; then
  printf '%s\n' 'Expected the Aeri (ytm-rs) window rule to target workspace 5.' >&2
  exit 1
fi

# Direct switching and focused-window transfers can still target workspace 5.
for workspace in 1 2 3 4 5; do
  assert_contains "\"Mod+$workspace\""
  assert_contains "\"Mod+Ctrl+$workspace\""
done

printf 'Niri home-row keyboard-layer tests passed.\n'
