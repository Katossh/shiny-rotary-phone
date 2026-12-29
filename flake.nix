{
  description = "NixOS workstation configuration with Niri and Noctalia";

  nixConfig = {
    extra-substituters = [
      "https://noctalia.cachix.org"
      "https://ezkea.cachix.org"
    ];
    extra-trusted-public-keys = [
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
      "ezkea.cachix.org-1:ioBmUbJTZIKsHmWWXPe1FSFbeVe+afhfgqgTSNd34eI="
    ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # Manage Flatpak applications declaratively.
    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=v0.8.0";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Keep Hermes on a stable release and preserve its own Nixpkgs input:
    # its package applies a patchelf fix for the patchelf version shipped there.
    hermes-agent.url = "github:NousResearch/hermes-agent/v1.1.2";

    # Use the maintained DSH package at the same version as the previous local derivation.
    # Keep its own Nixpkgs input: its package relies on hooks from that pinned revision.
    llm-agents.url = "github:numtide/llm-agents.nix/b6985d00952f0e3c0fd71d86ab8d4afedc2a7fe2";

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
