#!/usr/bin/env bash
set -Eeuo pipefail

script=${1:?usage: tests/bubblewrap.sh PATH_TO_BWRAP_SCRIPT}
test_root="$(mktemp -d)"
trap 'rm -rf "$test_root"' EXIT

home="$test_root/home"
project="$test_root/project"
mkdir -p \
  "$home/.ssh" \
  "$home/.config/azure" \
  "$home/.config/v2rayN" \
  "$home/.config/terraform.d" \
  "$home/.terraform.d" \
  "$home/.hermes" \
  "$home/.dsh" \
  "$home/.config/opencode" \
  "$home/.local/share/opencode" \
  "$home/.local/state/opencode" \
  "$home/.cache/opencode" \
  "$home/.cargo" \
  "$project" \
  "$test_root/bin"
printf '%s\n' 'dummy-hermes-token' > "$home/.hermes/credentials.json"
printf '%s\n' 'dummy-opencode-token' > "$home/.config/opencode/auth.json"
printf '%s\n' 'dummy-opencode-state' > "$home/.local/share/opencode/auth.json"
printf '%s\n' 'dummy-opencode-state-token' > "$home/.local/state/opencode/auth.json"
printf '%s\n' 'dummy-opencode-cache' > "$home/.cache/opencode/auth.json"
printf '%s\n' 'dummy-dsh-token' > "$home/.dsh/credentials.json"

bash_bin="$(realpath -e -- "$(command -v bash)")"
env_bin="$(realpath -e -- "$(command -v env)")"
command -v nix >/dev/null 2>&1 || {
  printf 'Bubblewrap tests require Nix on PATH.\n' >&2
  exit 1
}

cat >"$test_root/bin/bwrap" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
printf '%s\n' "$@" >"$BWRAP_ARGS_FILE"
MOCK
chmod +x "$test_root/bin/bwrap"

run_bwrap() {
  BWRAP_BIN="$test_root/bin/bwrap" \
    BASH_BIN="$bash_bin" \
    ENV_BIN="$env_bin" \
    BWRAP_ARGS_FILE="$test_root/args" \
    HOME="$home" \
    GOPROXY="https://user:secret@example.invalid" \
    "$bash_bin" -Eeuo pipefail "$script" "$@"
}

assert_arg() {
  if ! grep -Fxq -- "$1" "$test_root/args"; then
    printf 'Expected Bubblewrap argument not found: %s\n' "$1" >&2
    exit 1
  fi
}

# --home must hide cloud and Terraform credential directories.
run_bwrap dev --home "$project" -- nix --version >/dev/null
for protected in \
  /tmp/home/.ssh \
  /tmp/home/.config/azure \
  /tmp/home/.config/v2rayN \
  /tmp/home/.config/terraform.d \
  /tmp/home/.terraform.d \
  /tmp/home/.hermes \
  /tmp/home/.dsh \
  /tmp/home/.config/opencode \
  /tmp/home/.local/share/opencode \
  /tmp/home/.local/state/opencode \
  /tmp/home/.cache/opencode; do
  assert_arg "$protected"
done

# Private proxy URLs can embed credentials; GOPROXY must not cross the boundary.
if grep -Fq -- GOPROXY "$test_root/args"; then
  printf 'GOPROXY was unexpectedly forwarded into the sandbox.\n' >&2
  exit 1
fi

# A normal Cargo registry inside HOME remains available when explicitly requested.
mkdir -p "$home/.cargo/registry"
run_bwrap dev --cargo-cache "$project" -- nix --version >/dev/null
assert_arg "$home/.cargo/registry"
assert_arg /tmp/cargo-home/registry

# A symlink must not turn --cargo-cache into a path to protected credentials.
rm -rf "$home/.cargo/registry"
ln -s "$home/.ssh" "$home/.cargo/registry"
rm -f "$test_root/args"
if run_bwrap dev --cargo-cache "$project" -- nix --version >/dev/null 2>&1; then
  printf 'A Cargo registry symlink to ~/.ssh was accepted.\n' >&2
  exit 1
fi
[[ ! -e "$test_root/args" ]] || {
  printf 'Bubblewrap was invoked after rejecting a protected Cargo path.\n' >&2
  exit 1
}

# A symlink outside HOME is also rejected rather than bind-mounted.
outside="$test_root/outside"
mkdir -p "$outside"
rm -f "$home/.cargo/registry"
ln -s "$outside" "$home/.cargo/registry"
if run_bwrap dev --cargo-cache "$project" -- nix --version >/dev/null 2>&1; then
  printf 'A Cargo registry symlink outside HOME was accepted.\n' >&2
  exit 1
fi

# When CI supplies a real Bubblewrap binary, verify that hidden credentials are
# actually absent inside the resulting mount namespace, not merely listed in argv.
if [[ -n "${REAL_BWRAP_BIN:-}" ]]; then
  : "${REAL_BASH_BIN:?REAL_BASH_BIN must point to a Nix-store bash executable}"
  : "${REAL_ENV_BIN:?REAL_ENV_BIN must point to a Nix-store env executable}"

  run_real_bwrap() {
    BWRAP_BIN="$REAL_BWRAP_BIN" \
      BASH_BIN="$REAL_BASH_BIN" \
      ENV_BIN="$REAL_ENV_BIN" \
      HOME="$home" \
      PATH="${REAL_BASH_BIN%/bin/bash}/bin:${REAL_ENV_BIN%/bin/env}/bin:$PATH" \
      "$REAL_BASH_BIN" -Eeuo pipefail "$script" "$@"
  }

  # The hosted runner cannot configure loopback in an unshared network
  # namespace. This test targets filesystem mounts, so retain the runner network.
  run_real_bwrap dev --network --home "$project" -- bash -c '
    for secret in \
      "$HOME/.hermes/credentials.json" \
      "$HOME/.dsh/credentials.json" \
      "$HOME/.config/opencode/auth.json" \
      "$HOME/.local/share/opencode/auth.json" \
      "$HOME/.local/state/opencode/auth.json" \
      "$HOME/.cache/opencode/auth.json"; do
      if [[ -e "$secret" ]]; then
        printf "Sandbox exposed protected credential: %s\\n" "$secret" >&2
        exit 1
      fi
    done
  '
  printf 'Real Bubblewrap credential-isolation test passed.\\n'
fi

printf 'Bubblewrap isolation boundary tests passed.\\n'
