{
  description = "NixOS hosts hp600 and hp601 with declarative microvm guests";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    microvm = {
      url = "github:microvm-nix/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      microvm,
      ...
    }:
    let
      site = import ./sites/home.nix;

      hostDefs = {
        hp600 = { };
        hp601 = { };
      };

      mkHost =
        nodeName: _:
        nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = {
            inherit site nodeName;
          };
          modules = [
            microvm.nixosModules.host
            ./hosts/${nodeName}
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

      packages.x86_64-linux = nixpkgs.lib.foldl' (
        acc: nodeName: acc // mkRunners nodeName
      ) { } (builtins.attrNames site.hosts);
    };
}
