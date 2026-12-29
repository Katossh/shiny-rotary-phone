# Local inference memory limit

The workstation sets `RLIMIT_MEMLOCK` to **8 GiB** for the interactive user and services launched by that user's systemd manager. This is a per-process ceiling, not reserved RAM.

The limit is configured separately for PAM login sessions, the `user@` systemd service, and the user manager's default service limit. PAM values are in KiB (`8388608`); systemd reports bytes (`8589934592`).

This supports inference runtimes that use `mlock()` and otherwise report `Cannot allocate memory` or suggest increasing `RLIMIT_MEMLOCK`. Locked pages cannot be reclaimed through normal swapping, so do not raise the limit casually.

After applying the change, reboot so new login sessions and the user manager inherit it. Verify:

```sh
ulimit -Sl
ulimit -Hl
systemctl show "user@$(id -u).service" -p LimitMEMLOCK
grep '^DefaultLimitMEMLOCK=' /etc/systemd/user.conf
```

Expected values are `8388608` for both shell limits, `LimitMEMLOCK=8589934592`, and `DefaultLimitMEMLOCK=8G:8G`.

For a running inference process:

```sh
PID=<llama-server-pid>
grep 'Max locked memory' "/proc/$PID/limits"
grep '^VmLck:' "/proc/$PID/status"
```

A system-level service does not inherit the user manager's limit; set `LimitMEMLOCK=8G:8G` on that unit if needed.
