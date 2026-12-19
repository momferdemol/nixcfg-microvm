# Multi-node site definition

## What it provides

The flake models the whole site from one declarative plan in `nix/sites/home.nix`
and derives every host configuration from it.

- Shared LAN facts: CIDR, prefix length, gateway, bridge name, and reserved
  service addresses.
- NFS server and named exports, so consumers reference a share by name instead
  of repeating a server and path.
- One host entry per node: static address, uplink interface, and guest
  inventory.
- A `nixosConfigurations` entry for every node, with `site` and `nodeName`
  passed to the host modules as `specialArgs`.

Because every host shares one L2 segment, host addresses must be unique. Guest
entries omit addresses by default and obtain them from the LAN DHCP service; a
guest entry may declare an optional fixed `address` for an address outside the
DHCP scope.

## Behaviour

`flake.nix` maps a small `hostDefs` set to `nixpkgs.lib.nixosSystem`. Each host
imports the shared host modules and its own directory under `nix/hosts/`. The same
site plan also drives guest runner generation, so host wiring and guest wiring
cannot drift apart.

The plan is a plain Nix attrset rather than a module system, so it has no option
types or validation. A missing or misspelled host attribute surfaces during
evaluation.

## Scope

The plan owns static host addressing, optional fixed guest addresses, the named
shares, and the guest inventory. It does not own DHCP leases or router
configuration, or a node's hardware description; those live with the DHCP
server and `nix/hosts/<node>/hardware-configuration.nix` respectively.
