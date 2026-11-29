{
  description = "NixOS host hp600 and its declarative microvm guests";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    microvm = {
      url = "github:microvm-nix/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { self, nixpkgs, microvm, ... }:
    {
      nixosConfigurations.hp600 = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        modules = [
          microvm.nixosModules.host
          ./hosts/hp600
        ];
      };

      packages.x86_64-linux.unbound-runner =
        self.nixosConfigurations.hp600.config.microvm.vms.unbound.config.config.microvm.declaredRunner;
    };
}
