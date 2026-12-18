{
  description = "NixOS workstation configuration with Niri and Noctalia";

  nixConfig = {
    extra-substituters = [
      "https://cache.lantian.pub/lantian"
      "https://noctalia.cachix.org"
      "https://ezkea.cachix.org"
      "https://danielbodart.cachix.org"
    ];
    extra-trusted-public-keys = [
      "lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ="
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
      "ezkea.cachix.org-1:ioBmUbJTZIKsHmWWXPe1FSFbeVe+afhfgqgTSNd34eI="
      "danielbodart.cachix.org-1:751qv4GxLFJCThWMEw1WL6kUqY0DpF6oqPqsLKnnEwU="
    ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # Official Anthropic Linux desktop app, repackaged for NixOS.
    # Keep its own nixpkgs pin to reuse the publisher's Cachix builds.
    claude-desktop.url = "github:danielbodart/claude-desktop";

    # Manage Flatpak applications declaratively.
    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=v0.8.0";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Keep Hermes pinned to a stable release and preserve its own Nixpkgs input:
    # its package applies a patchelf fix for the patchelf version shipped there.
    hermes-agent.url = "github:NousResearch/hermes-agent/v1.0.7";

    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Use the upstream release branch and its pinned Nixpkgs for binary-cache compatibility.
    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel/release";

    # Keep Noctalia's own pinned nixpkgs: this is required for Cachix hits.
    noctalia.url = "github:noctalia-dev/noctalia/cachix";

    terminal-dotfiles = {
      url = "github:Katossh/terminal-dotfiles";
      flake = false;
    };
  };

  outputs =
    inputs@{
      nixpkgs,
      home-manager,
      nix-index-database,
      nix-flatpak,
      ...
    }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      workstation = nixpkgs.lib.nixosSystem {
        inherit system;

        specialArgs = {
          inherit inputs;
        };

        modules = [
          nix-flatpak.nixosModules.nix-flatpak
          nix-index-database.nixosModules.default
          home-manager.nixosModules.home-manager
          ./hosts/workstation
        ];
      };
    in
    {
      formatter.${system} = pkgs.nixfmt;

      # Keep the lightweight default shell for CI's Nix static analysis.
      # The workstation's general development toolchain is installed globally
      # by modules/nixos/development.nix instead of a second interactive shell.
      devShells.${system}.default = pkgs.mkShell {
        packages = with pkgs; [
          deadnix
          statix
        ];
      };

      nixosConfigurations = {
        inherit workstation;
      };
    };
}
