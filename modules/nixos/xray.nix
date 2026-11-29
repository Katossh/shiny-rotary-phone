_:

{
  # Pin Xray-core independently of the root Nixpkgs lock. The desktop module
  # installs this package in the system profile; Home Manager links its binary
  # into v2rayN's per-user core lookup path.
  nixpkgs.overlays = [
    (_final: prev: {
      xray = prev.callPackage ../../pkgs/xray { };
    })
  ];
}
