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
  "$home/.cargo" \
  "$project" \
  "$test_root/bin"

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
  /tmp/home/.terraform.d; do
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

printf 'Bubblewrap isolation boundary tests passed.\n'
