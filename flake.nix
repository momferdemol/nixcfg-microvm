{
  description = "NixOS hosts with declarative microvm guests";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    microvm = {
      url = "github:microvm-nix/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    agenix.url = "github:ryantm/agenix";
  };

  outputs =
    {
      self,
      nixpkgs,
      microvm,
      agenix,
      ...
    }:
    let
      site = import ./nix/lib/site-validation.nix {
        lib = nixpkgs.lib;
        site = import ./nix/sites/home.nix;
      };

      hostDefs = {
        hp1 = { };
        hp2 = { };
        tuf = { };
      };

      mkHost =
        nodeName: _:
        nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = {
            inherit site nodeName agenix;
          };
          modules = [
            microvm.nixosModules.host
            ./nix/hosts/${nodeName}
          ];
        };

      mkRunner = nodeName: guestName:
        self.nixosConfigurations.${nodeName}.config.microvm.vms.${guestName}.config.config.microvm.declaredRunner;

      mkRunners =
        nodeName:
        nixpkgs.lib.mapAttrs' (
          guestName: _:
          nixpkgs.lib.nameValuePair "${nodeName}-${guestName}-runner" (mkRunner nodeName guestName)
        ) site.hosts.${nodeName}.guests;
    in
    {
      nixosConfigurations = nixpkgs.lib.mapAttrs mkHost hostDefs;

      packages.x86_64-linux =
        let
          hostPackages = nixpkgs.lib.mapAttrs' (
            nodeName: host: nixpkgs.lib.nameValuePair nodeName host.config.system.build.toplevel
          ) self.nixosConfigurations;
        in
        nixpkgs.lib.foldl' (
          acc: nodeName: acc // mkRunners nodeName
        ) hostPackages (builtins.attrNames site.hosts);
    };
}
