#!/usr/bin/env bash
set -Eeuo pipefail

readonly NAME="arch-gaming"
readonly HOME_VOLUME="arch-gaming-home"
readonly BASE_IMAGE="localhost/arch-gaming:base"
readonly STATE_IMAGE="localhost/arch-gaming:state"
readonly RENDER_NODE="${ARCH_GAMING_RENDER_NODE:-/dev/dri/renderD128}"

die() {
  printf 'arch-gaming: %s\n' "$*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: arch-gaming <command>

Commands:
  build             Build/update the clean Arch base image.
  enter             Open the persistent gaming HOME with online networking.
  offline           Open the same environment with networking disabled.
  install PKG...    Install packages into the persistent Arch image.
  upgrade           Upgrade the persistent Arch image with pacman -Syu.
  reset-image       Discard package changes and return to the clean base image.
  status            Show the image and HOME volume state.
  destroy           Permanently delete the gaming HOME volume.
  help              Show this help.

The gaming HOME is a Podman-managed volume, not a bind mount of the host HOME.
Only the Wayland/PipeWire sockets and the selected GPU render node are exposed.
EOF
}

require_rootless_podman() {
  local rootless
  rootless="$(podman info --format '{{.Host.Security.Rootless}}' 2>/dev/null)" ||
    die "Podman is unavailable or not initialized."
  [[ "$rootless" == "true" ]] ||
    die "This environment requires rootless Podman. Do not run it with sudo."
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

  if ! podman volume exists "$HOME_VOLUME"; then
    podman volume create "$HOME_VOLUME" >/dev/null
    # A new named volume is root-owned. Set only its top-level directory to
    # the fixed in-container gamer UID; no host directory is mounted here.
    podman run --rm \
      --network=none \
      --userns=keep-id:uid=1000,gid=1000 \
      --user 0:0 \
      --volume "$HOME_VOLUME:/home/gamer" \
      "$image" /usr/bin/chown 1000:1000 /home/gamer
  fi
}

install_packages() {
  (($# > 0)) || die "Specify at least one package: arch-gaming install PKG..."
  local image temp_name
  image="$(current_image)"
  temp_name="${NAME}-pkg-$$"

  podman run --name "$temp_name" \
    --network=bridge \
    --userns=keep-id:uid=1000,gid=1000 \
    --user 0:0 \
    --cap-drop=ALL \
    --security-opt=no-new-privileges \
    --pids-limit=1024 \
    "$image" /usr/bin/pacman -S --needed --noconfirm "$@"

  podman commit "$temp_name" "$STATE_IMAGE" >/dev/null
  podman rm "$temp_name" >/dev/null
  printf 'Installed packages into %s.\n' "$STATE_IMAGE"
}

upgrade_image() {
  local image temp_name
  image="$(current_image)"
  temp_name="${NAME}-upgrade-$$"

  podman run --name "$temp_name" \
    --network=bridge \
    --userns=keep-id:uid=1000,gid=1000 \
    --user 0:0 \
    --cap-drop=ALL \
    --security-opt=no-new-privileges \
    --pids-limit=1024 \
    "$image" /usr/bin/pacman -Syu --noconfirm

  podman commit "$temp_name" "$STATE_IMAGE" >/dev/null
  podman rm "$temp_name" >/dev/null
  printf 'Updated persistent image: %s\n' "$STATE_IMAGE"
}

enter_environment() {
  local network_mode="$1"
  local runtime_dir wayland_socket pipewire_socket pulse_socket image
  local -a mounts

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
  [[ -r "$RENDER_NODE" && -w "$RENDER_NODE" ]] ||
    die "The current host user lacks read/write access to $RENDER_NODE. Check its uaccess ACL; do not expose all of /dev/dri."

  require_rootless_podman
  image="$(current_image)"
  ensure_home_volume

  mounts=(
    --mount "type=bind,src=$wayland_socket,dst=/run/user/1000/wayland-0"
  )

  pipewire_socket="$runtime_dir/pipewire-0"
  if [[ -S "$pipewire_socket" ]]; then
    pipewire_socket="$(realpath -e "$pipewire_socket")"
    mounts+=(--mount "type=bind,src=$pipewire_socket,dst=/run/user/1000/pipewire-0")
  fi

  pulse_socket="$runtime_dir/pulse/native"
  if [[ -S "$pulse_socket" ]]; then
    pulse_socket="$(realpath -e "$pulse_socket")"
    mounts+=(--mount "type=bind,src=$pulse_socket,dst=/run/user/1000/pulse-native")
  fi

  if podman container exists "${NAME}-session"; then
    die "A session container named ${NAME}-session already exists. Inspect it with: podman ps -a"
  fi

  local -a env_args=(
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

  printf 'Starting isolated Arch gaming environment (%s network).\n' "$network_mode"
  printf 'Persistent HOME volume: %s\n' "$HOME_VOLUME"

  podman run --rm --interactive --tty \
    --name "${NAME}-session" \
    --hostname "$NAME" \
    --userns=keep-id:uid=1000,gid=1000 \
    --user 1000:1000 \
    --cap-drop=ALL \
    --security-opt=no-new-privileges \
    --pids-limit=4096 \
    --shm-size=2g \
    --network="$network_mode" \
    --ipc=private \
    --pid=private \
    --uts=private \
    --cgroupns=private \
    --volume "$HOME_VOLUME:/home/gamer" \
    --device "$RENDER_NODE" \
    --tmpfs /tmp:rw,nosuid,nodev,size=8g \
    --tmpfs /var/tmp:rw,nosuid,nodev,size=2g \
    "${mounts[@]}" \
    "${env_args[@]}" \
    --workdir /home/gamer \
    "$image" /usr/bin/dbus-run-session -- /usr/bin/bash -l
}

command="${1:-enter}"
if (($# > 0)); then
  shift
fi

case "$command" in
  build|update)
    require_rootless_podman
    build_image
    ;;
  enter|shell)
    enter_environment bridge
    ;;
  offline)
    enter_environment none
    ;;
  install)
    require_rootless_podman
    install_packages "$@"
    ;;
  upgrade)
    require_rootless_podman
    upgrade_image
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
    podman image exists "$BASE_IMAGE" && printf 'Base image: %s\n' "$BASE_IMAGE" || true
    podman image exists "$STATE_IMAGE" && printf 'State image: %s\n' "$STATE_IMAGE" || true
    podman volume exists "$HOME_VOLUME" && podman volume inspect "$HOME_VOLUME" || printf 'HOME volume has not been created.\n'
    ;;
  destroy)
    if podman volume exists "$HOME_VOLUME"; then
      read -r -p "Permanently delete all files in $HOME_VOLUME? [y/N] " answer
      [[ "$answer" == [yY] || "$answer" == [yY][eE][sS] ]] || exit 0
      podman volume rm "$HOME_VOLUME"
    else
      printf 'HOME volume does not exist.\n'
    fi
    ;;
  help|-h|--help)
    usage
    ;;
  *)
    usage >&2
    exit 2
    ;;
esac
