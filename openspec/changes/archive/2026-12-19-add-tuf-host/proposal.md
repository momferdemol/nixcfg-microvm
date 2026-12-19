# Proposal

## Why

The site has a third physical host, `tuf`, installed with a minimal NixOS 26.05 system, but it is not yet a first-class member of the declarative site. The committed skeleton has a malformed site entry with the wrong uplink interface, no guest inventory, an empty host configuration, and no flake output, so the host cannot be built or deployed through this repository.

## What Changes

- Complete the `tuf` entry in `nix/sites/home.nix`: static address `192.168.10.13` (outside the router DHCP range), uplink `enp4s0`, and an empty `guests` set; fix the block structure and update host-wide wording that still assumes only two nodes.
- Add `tuf` to `hostDefs` in `flake.nix` so `nixosConfigurations.tuf` and the `tuf` host package are produced, with no guest runner packages because `tuf` has no guests.
- Populate `nix/hosts/tuf/default.nix` to import the shared host modules and the committed target-generated hardware configuration, with `system.stateVersion = "26.05"` and no role modules.
- Generalize the host baseline comment and documentation that describe microcode activation as Intel-only, since `tuf` uses the AMD microcode line in its hardware file; fix the `tuf` README motherboard typo.
- Update the flake description so it no longer names only `hp1` and `hp2`.

This does not add roles, guests, DNS zones, or secrets to `tuf`, and does not change the behavior of `hp1` or `hp2`.

## Capabilities

### New Capabilities

- `host-onboarding`: declarative site host entries, per-host flake outputs, shared baseline composition, hardware adaptation, and role opt-in for physical hosts.

### Modified Capabilities

None.

## Impact

Affected files: `nix/sites/home.nix`, `flake.nix`, `nix/hosts/tuf/default.nix`, `nix/modules/host/base.nix`, `nix/hosts/tuf/README.md`, `README.md`, and `docs/feature/host-baseline.md`. No changes to guest definitions, secrets, edge proxy configuration, or site validation.
