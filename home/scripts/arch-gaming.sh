#!/usr/bin/env bash
set -Eeuo pipefail

readonly NAME="arch-gaming"
readonly GAMING_USER="arch-gaming"
readonly GAMING_HOME="/var/lib/arch-gaming"
readonly BASE_IMAGE="localhost/arch-gaming:base"
readonly STATE_IMAGE="localhost/arch-gaming:state"
readonly RENDER_NODE="${ARCH_GAMING_RENDER_NODE:-/dev/dri/renderD128}"
readonly SETFACL_BIN="${ARCH_GAMING_SETFACL}"

PODMAN_BIN="$(command -v podman)"
readonly PODMAN_BIN
GAMING_UID="$(id -u "$GAMING_USER" 2>/dev/null)" ||
  { printf 'arch-gaming: system user %s is missing; apply the NixOS configuration first.\n' "$GAMING_USER" >&2; exit 1; }
readonly GAMING_UID
readonly GAMING_RUNTIME_DIR="/run/user/$GAMING_UID"

die() {
  printf 'arch-gaming: %s\n' "$*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: arch-gaming <command>

Commands:
  build             Build/update the clean Arch base image.
  run               Start an interactive session (networking disabled by default).
  enter             Alias for run.
  online            Start the same environment with isolated bridge networking.
  offline           Alias for run.
  install PKG...    Install packages into the persistent Arch image.
  upgrade           Upgrade the persistent Arch image with pacman -Syu.
  copy-in FILE PATH Copy one file into a running gaming session.
  reset-image       Discard package changes and return to the clean base image.
  status            Show the image and HOME volume state.
  destroy           Permanently delete the gaming HOME volume.
  help              Show this help.

Podman runs as the dedicated host account arch-gaming. The container HOME is
a Podman-managed volume; no host HOME or project directory is mounted.
EOF
}

as_gaming() {
  [[ -d "$GAMING_RUNTIME_DIR" ]] ||
    die "The arch-gaming user runtime is missing. Ensure linger is enabled and apply the NixOS configuration."
  sudo -u "$GAMING_USER" -- env \
    PATH="$PATH" \
    HOME="$GAMING_HOME" \
    XDG_RUNTIME_DIR="$GAMING_RUNTIME_DIR" \
    DBUS_SESSION_BUS_ADDRESS="unix:path=$GAMING_RUNTIME_DIR/bus" \
    "$@"
}

podman() {
  as_gaming "$PODMAN_BIN" "$@"
}

require_rootless_podman() {
  local rootless
  rootless="$(podman info --format '{{.Host.Security.Rootless}}' 2>/dev/null)" ||
    die "Rootless Podman for $GAMING_USER is unavailable. Check its user manager and subordinate UID/GID ranges."
  [[ "$rootless" == "true" ]] ||
    die "The gaming environment requires rootless Podman. Never run it as root."
}

current_image() {
  if podman image exists "$STATE_IMAGE"; then
    printf '%s\n' "$STATE_IMAGE"
  elif podman image exists "$BASE_IMAGE"; then
    printf '%s\n' "$BASE_IMAGE"
  else
    die "No image found. Run: arch-gaming build"
  fi
}

build_image() {
  podman build --pull=always \
    --tag "$BASE_IMAGE" \
    --file "$ARCH_GAMING_CONTAINERFILE" \
    "$ARCH_GAMING_CONTEXT"
}

ensure_home_volume() {
  local image
  image="$(current_image)"

  if ! podman volume exists "$NAME-home"; then
    podman volume create "$NAME-home" >/dev/null
  fi

  # The named volume is owned by container UID 1000. Reapplying this one
  # top-level ownership is cheap and repairs an interrupted initialization.
  podman run --rm \
    --network=none \
    --userns=keep-id:uid=1000,gid=1000 \
    --user 0:0 \
    --volume "$NAME-home:/home/gamer" \
    "$image" /usr/bin/chown 1000:1000 /home/gamer
}

run_image_maintenance() {
  local temp_name="$1"
  shift
  local image
  image="$(current_image)"

  if ! podman run --name "$temp_name" \
    --network=bridge \
    --userns=keep-id:uid=1000,gid=1000 \
    --user 0:0 \
    --pids-limit=1024 \
    "$image" "$@"; then
    podman rm "$temp_name" >/dev/null 2>&1 || true
    return 1
  fi

  if ! podman commit "$temp_name" "$STATE_IMAGE" >/dev/null; then
    printf 'arch-gaming: image commit failed; keeping stopped container %s for recovery.\n' "$temp_name" >&2
    return 1
  fi
  podman rm "$temp_name" >/dev/null
}

declare -a ACL_PATHS=()

grant_acl() {
  local path="$1"
  local permissions="$2"
  local existing

  for existing in "${ACL_PATHS[@]}"; do
    [[ "$existing" == "$path" ]] && return 0
  done

  sudo "$SETFACL_BIN" -m "u:$GAMING_USER:$permissions" "$path"
  ACL_PATHS+=("$path")
}

cleanup_acl() {
  local path
  for path in "${ACL_PATHS[@]}"; do
    if ! sudo "$SETFACL_BIN" -x "u:$GAMING_USER" "$path" 2>/dev/null; then
      printf 'arch-gaming: could not revoke temporary ACL on %s; it will disappear when the desktop session ends.\n' "$path" >&2
    fi
  done
}

enter_environment() {
  local network_mode="$1"
  local runtime_dir wayland_socket pipewire_socket pulse_socket pulse_parent image
  local -a mounts device_args env_args

  [[ -n "${XDG_RUNTIME_DIR:-}" ]] ||
    die "XDG_RUNTIME_DIR is not set. Run this from your Niri desktop session."
  [[ -n "${WAYLAND_DISPLAY:-}" ]] ||
    die "WAYLAND_DISPLAY is not set. Run this from your Niri desktop session."

  runtime_dir="$XDG_RUNTIME_DIR"
  if [[ "$WAYLAND_DISPLAY" = /* ]]; then
    wayland_socket="$(realpath -e "$WAYLAND_DISPLAY")"
  else
    wayland_socket="$(realpath -e "$runtime_dir/$WAYLAND_DISPLAY")"
  fi
  [[ -S "$wayland_socket" ]] ||
    die "Wayland socket is missing or is not a Unix socket: $wayland_socket"

  [[ -c "$RENDER_NODE" ]] ||
    die "GPU render node not found: $RENDER_NODE"
  if ! as_gaming test -r "$RENDER_NODE" || ! as_gaming test -w "$RENDER_NODE"; then
    die "$GAMING_USER cannot access $RENDER_NODE. Check its render-group membership."
  fi

  require_rootless_podman
  image="$(current_image)"
  ensure_home_volume

  # Temporarily grant the dedicated account traversal and access to only the
  # specific desktop sockets mounted into the container. The entire runtime
  # directory and the host D-Bus socket remain inaccessible.
  sudo -v
  ACL_PATHS=()
  trap cleanup_acl EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM

  grant_acl "$runtime_dir" "--x"
  grant_acl "$wayland_socket" "rw-"

  mounts=(
    --mount "type=bind,src=$wayland_socket,dst=/run/user/1000/wayland-0"
  )

  pipewire_socket="$runtime_dir/pipewire-0"
  if [[ -S "$pipewire_socket" ]]; then
    pipewire_socket="$(realpath -e "$pipewire_socket")"
    grant_acl "$pipewire_socket" "rw-"
    mounts+=(--mount "type=bind,src=$pipewire_socket,dst=/run/user/1000/pipewire-0")
  fi

  pulse_socket="$runtime_dir/pulse/native"
  if [[ -S "$pulse_socket" ]]; then
    pulse_socket="$(realpath -e "$pulse_socket")"
    pulse_parent="$(dirname "$pulse_socket")"
    if [[ "$pulse_parent" != "$runtime_dir" ]]; then
      grant_acl "$pulse_parent" "--x"
    fi
    grant_acl "$pulse_socket" "rw-"
    mounts+=(--mount "type=bind,src=$pulse_socket,dst=/run/user/1000/pulse-native")
  fi

  if podman container exists "${NAME}-session"; then
    die "A session container named ${NAME}-session already exists in the dedicated Podman store."
  fi

  env_args=(
    --env HOME=/home/gamer
    --env USER=gamer
    --env LOGNAME=gamer
    --env XDG_RUNTIME_DIR=/run/user/1000
    --env WAYLAND_DISPLAY=wayland-0
    --env XDG_SESSION_TYPE=wayland
    --env PIPEWIRE_REMOTE=pipewire-0
  )
  if [[ -S "$runtime_dir/pulse/native" ]]; then
    env_args+=(--env PULSE_SERVER=unix:/run/user/1000/pulse-native)
  fi

  device_args=(--device "$RENDER_NODE")
  if [[ -c /dev/ntsync ]]; then
    device_args+=(--device /dev/ntsync)
  fi

  printf 'Starting isolated Arch gaming environment (%s network).\n' "$network_mode"
  printf 'Podman account: %s; persistent HOME volume: %s-home\n' "$GAMING_USER" "$NAME"

  podman run --rm --interactive --tty \
    --name "${NAME}-session" \
    --hostname "$NAME" \
    --runtime=crun \
    --userns=keep-id:uid=1000,gid=1000 \
    --user 1000:1000 \
    --group-add=keep-groups \
    --cap-drop=ALL \
    --security-opt=no-new-privileges \
    --pids-limit=4096 \
    --shm-size=2g \
    --network="$network_mode" \
    --ipc=private \
    --pid=private \
    --uts=private \
    --cgroupns=private \
    --volume "$NAME-home:/home/gamer" \
    "${device_args[@]}" \
    --tmpfs /tmp:rw,nosuid,nodev,size=8g \
    --tmpfs /var/tmp:rw,nosuid,nodev,size=2g \
    "${mounts[@]}" \
    "${env_args[@]}" \
    --workdir /home/gamer \
    "$image" /usr/bin/dbus-run-session -- /usr/bin/bash -l
}

copy_into_session() {
  (($# == 2)) || die "Usage: arch-gaming copy-in SOURCE_FILE /path/inside/container"
  local source="$1"
  local destination="$2"
  local staging
  staging="$GAMING_HOME/inbox/$(basename -- "$source")"

  [[ -f "$source" ]] || die "Source file not found: $source"
  podman container exists "${NAME}-session" ||
    die "No active gaming session. Run arch-gaming enter first."

  sudo install -d -o "$GAMING_USER" -g "$GAMING_USER" -m 0700 "$GAMING_HOME/inbox"
  sudo install -o "$GAMING_USER" -g "$GAMING_USER" -m 0600 -- "$source" "$staging"
  if ! podman cp "$staging" "${NAME}-session:$destination"; then
    sudo rm -f -- "$staging"
    return 1
  fi
  sudo rm -f -- "$staging"
}

command="${1:-run}"
if (($# > 0)); then
  shift
fi

case "$command" in
  help|-h|--help)
    usage
    exit 0
    ;;
esac

require_rootless_podman

case "$command" in
  build|update)
    build_image
    ;;
  run|enter|shell|offline)
    enter_environment none
    ;;
  online)
    enter_environment bridge
    ;;
  install)
    (($# > 0)) || die "Specify at least one package: arch-gaming install PKG..."
    run_image_maintenance "${NAME}-pkg-$$" /usr/bin/pacman -S --needed --noconfirm "$@"
    printf 'Installed packages into %s.\n' "$STATE_IMAGE"
    ;;
  upgrade)
    run_image_maintenance "${NAME}-upgrade-$$" /usr/bin/pacman -Syu --noconfirm
    printf 'Updated persistent image: %s\n' "$STATE_IMAGE"
    ;;
  copy-in)
    copy_into_session "$@"
    ;;
  reset-image)
    if podman image exists "$STATE_IMAGE"; then
      read -r -p "Delete package changes in $STATE_IMAGE? [y/N] " answer
      [[ "$answer" == [yY] || "$answer" == [yY][eE][sS] ]] || exit 0
      podman image rm "$STATE_IMAGE"
    else
      printf 'No customized image exists.\n'
    fi
    ;;
  status)
    if podman image exists "$BASE_IMAGE"; then
      printf 'Base image: %s\n' "$BASE_IMAGE"
    fi
    if podman image exists "$STATE_IMAGE"; then
      printf 'State image: %s\n' "$STATE_IMAGE"
    fi
    if podman volume exists "$NAME-home"; then
      podman volume inspect "$NAME-home"
    else
      printf 'HOME volume has not been created.\n'
    fi
    ;;
  destroy)
    if podman volume exists "$NAME-home"; then
      read -r -p "Permanently delete all files in $NAME-home? [y/N] " answer
      [[ "$answer" == [yY] || "$answer" == [yY][eE][sS] ]] || exit 0
      podman volume rm "$NAME-home"
    else
      printf 'HOME volume does not exist.\n'
    fi
    ;;
  *)
    usage >&2
    exit 2
    ;;
esac
