{ pkgs, ... }:

let
  libagw = pkgs.callPackage ./packages/libagw.nix { };

  # This is recovery infrastructure, not an ordinary desktop application.
  # Keep the source pinned and install it immediately after core connectivity.
  amneziaVpn = pkgs.amnezia-vpn.overrideAttrs (
    _: previousAttrs: {
      version = "5.1.0.6";

      src = pkgs.fetchFromGitHub {
        owner = "amnezia-vpn";
        repo = "amnezia-client";
        rev = "ac175c8a8147cfe56f98c8372ec17ea2ba00bb02";
        hash = "sha256-o09F55FjmlBXtFTWwWmAOsea+56QlJiA4DuRFuBVtRI=";
        fetchSubmodules = true;

        postCheckout = ''
          git -C "$out" rev-parse --short HEAD > "$out/.git-revision"
          git -C "$out" show -s --format=%ct HEAD > "$out/.source-date-epoch"
        '';
      };

      postPatch = (previousAttrs.postPatch or "") + ''
        substituteInPlace client/CMakeLists.txt \
          --replace-fail 'find_package(libagw REQUIRED)' 'add_library(amnezia::libagw STATIC IMPORTED)
        set_target_properties(amnezia::libagw PROPERTIES
          IMPORTED_LOCATION "${libagw}/lib/libagw.a"
          INTERFACE_INCLUDE_DIRECTORIES "${libagw}/include")'
      '';

      buildInputs = previousAttrs.buildInputs ++ [
        pkgs.kdePackages.qthttpserver
      ];

      preConfigure = (previousAttrs.preConfigure or "") + ''
        export SOURCE_DATE_EPOCH=1793636632
        export DEV_AGW_PUBLIC_KEY="''${DEV_AGW_PUBLIC_KEY%$'\n'}"
        export PROD_AGW_PUBLIC_KEY="''${PROD_AGW_PUBLIC_KEY%$'\n'}"
      '';
    }
  );
in
{
  imports = [
    ./xray.nix
    ./tor.nix
  ];

  # TUN is required by tunnel clients and belongs with the bootstrap tools.
  boot.kernelModules = [ "tun" ];

  environment.systemPackages = [
    pkgs.v2rayn
    pkgs.xray
  ];

  programs.amnezia-vpn = {
    enable = true;
    package = amneziaVpn;
  };
}
