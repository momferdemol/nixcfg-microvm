# Tasks

## 1. Site plan and flake wiring

- [x] 1.1 Fix the `tuf` entry in `nix/sites/home.nix` to declare `address = "192.168.10.13"`, `uplink = "enp4s0"`, and `guests = { }`, repair the block structure, and update the "both nodes" comment to cover all hosts; verify `nix-instantiate --eval --strict --json -E '(import ./nix/sites/home.nix).hosts.tuf'` evaluates and reports `.13`, `enp4s0`, and an empty guest set.
- [x] 1.2 Add `tuf = { };` to `hostDefs` in `flake.nix` and update the flake description so it no longer names only `hp1` and `hp2`; verify `nix --extra-experimental-features 'nix-command flakes' eval .#nixosConfigurations --apply builtins.attrNames` lists `hp1`, `hp2`, and `tuf`.

## 2. Node configuration and outputs

- [x] 2.1 Populate `nix/hosts/tuf/default.nix` to import `../../modules/host` and `./hardware-configuration.nix` and set `system.stateVersion = "26.05"`, with no role imports such as `app-dns.nix`; verify `nix --extra-experimental-features 'nix-command flakes' eval .#nixosConfigurations.tuf.config.networking.hostName` reports `tuf`, state version reports `26.05`, and `services.unbound.enable` reports `false`.
- [x] 2.2 Verify the generated network configuration places `192.168.10.13/24` on `br0` with gateway `192.168.10.1` and makes `enp4s0` a DHCP-disabled bridge member; check via `nix eval` of the `tuf` `systemd.network` configuration.
- [x] 2.3 Verify the flake outputs build and no guest runners are created for `tuf`: build `.#tuf` with `nix build` and inspect `nix flake show --json` or `nix eval .#packages.x86_64-linux --apply builtins.attrNames` to confirm `tuf` exists and only the existing `hp1`/`hp2` runner packages are present.

## 3. Baseline wording and documentation

- [x] 3.1 Generalize the microcode comment in `nix/modules/host/base.nix` and the microcode wording in `docs/feature/host-baseline.md` to cover both Intel and AMD hosts; verify no Intel-only wording remains in those locations and evaluate `.#nixosConfigurations.tuf.config.hardware.cpu.amd.updateMicrocode` as `true` while `.#nixosConfigurations.hp1.config.hardware.cpu.intel.updateMicrocode` remains `true`.
- [x] 3.2 Fix the `tuf` README motherboard typo `B5500-PLUS` to `B550-PLUS` and check the hardware notes match the generated hardware file; verify with a read of `nix/hosts/tuf/README.md` and `nix/hosts/tuf/hardware-configuration.nix`.

## 4. Integration and deployment verification

- [x] 4.1 Verify the repository-wide flake evaluation succeeds with the site validation active and all three host configurations present; run `nix --extra-experimental-features 'nix-command flakes' flake check --no-build` or evaluate all `nixosConfigurations` and confirm no evaluation errors.
- [x] 4.2 Before the first switch, confirm you hold the private key matching the public key in `nix/lib/keys.nix`; verify by locating the matching key locally and confirming the commit enables key-only `operator` access.
- [x] 4.3 Deploy the first switch to the target at `192.168.10.30` using the copied repository or a `path:` flake reference, then reboot; verify `tuf` is reachable at `192.168.10.13`, `br0` holds the static address, `enp4s0` is up with no IPv4 address, the default route is via `192.168.10.1`, DNS resolves through the gateway, and `ssh operator@192.168.10.13 'sudo -n true'` succeeds.
- [x] 4.4 Confirm the temporary `192.168.10.30` DHCP address is gone after reboot and that the previous `/etc/nixos` base configuration is no longer active; verify with `ip -br addr` and `readlink -f /run/current-system`.

## Workflow follow-up

- Archive the change after review and deployment verification are complete.
- Consider a separate follow-up to derive `hostDefs` from `site.hosts` and extend `site-validation` to host entries so host names, addresses, and uplinks cannot drift.
