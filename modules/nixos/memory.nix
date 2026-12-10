_:

{
  # Restrict Transparent Huge Pages to memory regions that explicitly request
  # them with MADV_HUGEPAGE; do not enable system-wide THP allocation.
  boot.kernelParams = [ "transparent_hugepage=madvise" ];

  # Mount all of /tmp as tmpfs with an 8 GiB upper limit. This is a
  # capacity ceiling, not RAM reserved at boot; see user-configuration.md.
  boot.tmp = {
    useTmpfs = true;
    tmpfsSize = "8G";
  };

  # Compressed RAM swap absorbs short memory spikes without writing VM or
  # application pages to an unencrypted disk swap device.
  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 50;
  };

  systemd = {
    # Apply the THP defragmentation policy after sysfs is available. This
    # repository does not set the THP enabled mode; ZRAM settings are unchanged.
    tmpfiles.rules = [
      "w /sys/kernel/mm/transparent_hugepage/defrag - - - - defer+madvise"
    ];

    # Keep the desktop user's cgroup outside oomd's kill policy. Under sustained
    # memory pressure, make VM cgroups in machine.slice eligible instead.
    oomd = {
      enable = true;
      enableUserSlices = false;
    };

    slices."machine".sliceConfig = {
      MemoryAccounting = true;
      ManagedOOMMemoryPressure = "kill";
      ManagedOOMMemoryPressureLimit = "75%";
      ManagedOOMMemoryPressureDurationSec = "30s";
    };
  };
}
