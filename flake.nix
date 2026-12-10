{
  description = "rvo per-project NixOS dev VMs + portable home-manager config";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    claude-code-nix = {
      url = "github:sadjow/claude-code-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, home-manager, claude-code-nix, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      # Shared home-manager wiring used by every nixosConfiguration.
      # users.<name>.imports is owned by each host file so GUI hosts can layer
      # gui.nix on top of common.nix without affecting headless hosts.
      hmModule = {
        home-manager.useGlobalPkgs = true;
        home-manager.useUserPackages = true;
        home-manager.extraSpecialArgs = { inherit claude-code-nix; };
      };

      # name is the nixosConfigurations attribute, passed on as hostConfigName
      # for hosts whose hostname does not match it (see programs.nh in base.nix).
      mkHost = name: hostFile:
        nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = {
            inherit claude-code-nix;
            hostConfigName = name;
          };
          modules = [
            hostFile
            home-manager.nixosModules.home-manager
            hmModule
          ];
        };
    in
    {
      nixosConfigurations = nixpkgs.lib.mapAttrs mkHost {
        proj-api = ./hosts/proj-api.nix;
        desktop-work = ./hosts/desktop-work.nix;
        dev-desktop = ./hosts/dev-desktop.nix;
        laptop = ./hosts/laptop.nix;
        raiser-dev = ./hosts/raiser-dev.nix;
        dev-vm = ./hosts/dev-vm.nix;
      };

      homeConfigurations.rvo = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        extraSpecialArgs = { inherit claude-code-nix; };
        modules = [
          ./home/common.nix
          {
            home.username = "rvo";
            home.homeDirectory = "/home/rvo";
            home.stateVersion = "26.05";
          }
        ];
      };
    };
}
