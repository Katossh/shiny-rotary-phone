_:

{
  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];

      # Keep builds sandboxed and restrict who can talk to the daemon.
      sandbox = true;
      allowed-users = [
        "root"
        "@wheel"
      ];
      trusted-users = [ "root" ];
      require-sigs = true;

      # Apply bounded network timeouts and retries to Nix transfers globally.
      connect-timeout = 10;
      stalled-download-timeout = 30;
      filetransfer-retry-attempts = 3;

      # Noctalia publishes its own cache; other packages fall back to the
      # configured Nix substituters or build locally.
      extra-substituters = [ "https://noctalia.cachix.org" ];
      extra-trusted-public-keys = [
        "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
      ];
    };

    # Weekly garbage collection also removes profile generations older than
    # seven days, allowing their now-unreferenced store paths to be reclaimed.
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 7d";
    };

    # Deduplicate identical store files once a week, Sunday at 03:45.
    optimise = {
      automatic = true;
      dates = [ "Sun 03:45" ];
    };
  };
}
