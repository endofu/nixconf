{
  description = "NixOS and Darwin configurations";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nixpkgs-2405.url = "github:NixOS/nixpkgs/nixos-24.05";
    nixpkgs-2411.url = "github:NixOS/nixpkgs/nixos-24.11";

    darwin = {
      url = "github:LnL7/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    herdr = {
      url = "github:ogulcancelik/herdr";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-hardware = {
      url = "github:soopyc/nixos-hardware/apple-t2-updates";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    promptvault = {
      url = "git+https://codeberg.org/sdmnt/PromptVault";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    linear-cli = {
      url = "github:schpet/linear-cli/stable";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      darwin,
      home-manager,
      ...
    }@inputs:
    let
      # supportedSystems = [
      #   "x86_64-linux"
      #   "aarch64-linux"
      #   "x86_64-darwin"
      #   "aarch64-darwin"
      # ];
      # forAllSystems = nixpkgs.lib.genAttrs supportedSystems;

      # NixOS configuration helpers
      nixosSystem =
        system: hostname: modules:
        nixpkgs.lib.nixosSystem {
          system = system;
          modules = [
            ./hosts/nixos/${hostname}
            ./modules/nixos
            ./modules/common
            home-manager.nixosModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.backupFileExtension = "bak";
              home-manager.extraSpecialArgs = {
                inherit inputs;
                inherit self;

              };
            }
          ]
          ++ modules;

          specialArgs = {
            inherit inputs;
            inherit self;
          };
        };

      # Darwin configuration helpers
      darwinSystem =
        system: hostname: modules:
        darwin.lib.darwinSystem {
          system = system;
          modules = [
            {
              nixpkgs.config.allowBroken = true;
              # nixpkgs.overlays = [
              #   (final: prev: {
              #     chromaprint = prev.chromaprint.overrideAttrs (old: {
              #       doCheck = false;
              #     });
              #     kvazaar = prev.kvazaar.overrideAttrs (old: {
              #       doCheck = false;
              #     });
              #   })
              # ];
            }
            # {
            #   nixpkgs.overlays = [
            #     (final: prev: {
            #       nodejs_20 = inputs.nixpkgs-2411.legacyPackages.${system}.nodejs_20;
            #     })
            #   ];
            # }
            ./hosts/darwin/${hostname}
            ./modules/darwin
            ./modules/common
            home-manager.darwinModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.backupFileExtension = "bak";
              home-manager.extraSpecialArgs = {
                inherit inputs;
                inherit self;
              };
            }
          ]
          ++ modules;

          specialArgs = {
            inherit inputs;
            inherit self;
          };
        };
    in
    {
      # NixOS configurations
      nixosConfigurations = {
        elaine = nixosSystem "x86_64-linux" "elaine" [ ];
        sparta = nixosSystem "x86_64-linux" "sparta" [ ];
        delos = nixosSystem "x86_64-linux" "delos" [ ];
        elysium = nixosSystem "x86_64-linux" "elysium" [
          inputs.nixos-hardware.nixosModules.apple-t2
        ];
      };

      # Darwin configurations
      darwinConfigurations = {
        arcadia = darwinSystem "x86_64-darwin" "arcadia" [ ];
        samos = darwinSystem "aarch64-darwin" "samos" [ ];

      };

      # # Custom packages
      # packages = forAllSystems (
      #   system:
      #   import ./pkgs {
      #     pkgs = nixpkgs.legacyPackages.${system};
      #   }
      # );

      # Development shell
      # devShells = forAllSystems (system: {
      #   default = nixpkgs.legacyPackages.${system}.mkShell {
      #     packages = with nixpkgs.legacyPackages.${system}; [
      #       nixfmt
      #       nil
      #     ];
      #   };
      # });
    };
}
