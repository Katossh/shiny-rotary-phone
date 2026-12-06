{ config, ... }:

{
  # Install Firejail for explicit, per-command sandboxing. Applications are
  # deliberately not wrapped globally; opt in when launching an application.
  programs.firejail.enable = true;

  security = {
    polkit.enable = true;
    protectKernelImage = true;

    # Local inference can mlock model/runtime buffers. PAM limits are in KiB;
    # keep this scoped to the configured interactive user.
    pam.loginLimits = [
      {
        domain = config.starforge.user.username;
        type = "soft";
        item = "memlock";
        value = "8388608";
      }
      {
        domain = config.starforge.user.username;
        type = "hard";
        item = "memlock";
        value = "8388608";
      }
    ];

    sudo = {
      wheelNeedsPassword = true;
      extraConfig = ''
        Defaults timestamp_timeout=5
        Defaults passwd_tries=3
        Defaults insults
        Defaults use_pty
      '';
    };

    # Audit privileged command execution. This is deliberately narrower than
    # auditing every syscall, which would create substantial desktop noise.
    audit = {
      enable = true;

      # The kernel reported backlog exhaustion at the 1024-entry Nixpkgs
      # default. Increase the queue to absorb larger audit-event bursts.
      backlogLimit = 8192;

      rules = [
        "-a always,exit -F arch=b64 -S execve -F euid=0 -k privileged_exec"
        "-a always,exit -F arch=b32 -S execve -F euid=0 -k privileged_exec"
      ];
    };

    auditd.enable = true;
  };

  # user@.service owns the per-user systemd manager. PAM limits do not cover
  # this unit, so raise its ceiling explicitly; the manager then passes the
  # configured default to services it starts.
  systemd.services."user@".serviceConfig.LimitMEMLOCK = "8G:8G";

  # Default RLIMIT_MEMLOCK for services launched by the per-user manager.
  systemd.user.settings.Manager.DefaultLimitMEMLOCK = "8G:8G";

  # Keep the kernel's default Lockdown mode instead of forcing
  # integrity/confidentiality lockdown from the command line. Either forced
  # mode also gates module loading on signatures trusted by the running
  # kernel, even without module.sig_enforce=1. Keep the separate Nixpkgs
  # certificate-bundle integration in boot.nix, but do not force this gate
  # until its runtime trust path and required external modules are verified.
  # Secure Boot remains configured separately in modules/nixos/boot.nix.
  #
  # Favor CPU throughput over speculative-execution vulnerability protection.
  # This disables the kernel's optional CPU mitigations and no longer requests
  # SMT shutdown. The security trade-off is documented in docs/security-audit.md.
  boot.kernelParams = [
    "mitigations=off"
    "slab_nomerge"
    "page_alloc.shuffle=1"
    "randomize_kstack_offset=on"
    # Keep zram as the only compressed swap layer; do not stack zswap over it.
    "zswap.enabled=0"
  ];

  boot.kernel.sysctl = {
    "kernel.dmesg_restrict" = 1;
    "kernel.kptr_restrict" = 2;
    "kernel.yama.ptrace_scope" = 1;
    "kernel.unprivileged_bpf_disabled" = 1;
    "net.core.bpf_jit_harden" = 2;

    "fs.protected_hardlinks" = 1;
    "fs.protected_symlinks" = 1;
    "fs.protected_fifos" = 2;
    "fs.protected_regular" = 2;

    "net.ipv4.conf.all.accept_redirects" = 0;
    "net.ipv4.conf.default.accept_redirects" = 0;
    "net.ipv4.conf.all.accept_source_route" = 0;
    "net.ipv4.conf.default.accept_source_route" = 0;
    "net.ipv4.conf.all.send_redirects" = 0;
    "net.ipv4.conf.default.send_redirects" = 0;

    "net.ipv6.conf.all.accept_redirects" = 0;
    "net.ipv6.conf.default.accept_redirects" = 0;

    # Memory and scheduler tuning requested for this workstation.
    "vm.swappiness" = 150;
    "vm.page-cluster" = 0;
    "vm.dirty_background_bytes" = 67108864;
    "vm.dirty_bytes" = 268435456;
    # Avoid intentional split-lock throttling; split-lock events remain logged.
    # This allows a local split-lock workload to cause system-wide contention.
    "kernel.split_lock_mitigate" = 0;
  };
}
