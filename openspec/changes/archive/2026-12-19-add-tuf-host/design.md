# Design

## Context

See `proposal.md` for motivation. The repository already models hosts as site-plan entries consumed by `nix/sites/home.nix`, `nix/lib/site-validation.nix`, `nix/modules/host/*`, and `flake.nix`. The committed `chore: tuf skeleton` added `nix/hosts/tuf/hardware-configuration.nix` and a partial site entry, but left the node configuration empty and the site entry structurally invalid.

Read-only inspection of the target at `192.168.10.30` showed NixOS 26.05 (`stateVersion = "26.05"`), uplink `enp4s0`, a 3.6 TB NVMe install with root/swap/boot partitions, systemd-boot, and `kvm-amd` plus the AMD microcode line in its generated hardware file. The committed hardware file matches the target's `/etc/nixos/hardware-configuration.nix`. The target currently runs the base install with NetworkManager, root password login, and a temporary DHCP address.

`nix/modules/host/guests.nix` and `flake.nix` both read `site.hosts.<node>.guests` unconditionally, so the entry must include `guests = { }` even though `tuf` has no guests. `tuf` has no current role; in particular it must not import `nix/modules/host/app-dns.nix`.

## Goals / Non-Goals

**Goals:**

- Make `tuf` a complete site-plan host with static address `192.168.10.13`, uplink `enp4s0`, and an empty guest inventory.
- Expose buildable `nixosConfigurations.tuf` and `packages.x86_64-linux.tuf` outputs with the shared host baseline and no guest runners.
- Keep the committed hardware file and initial `system.stateVersion = "26.05"`.
- Make baseline comments and feature docs accurate for an AMD host while preserving Intel host behavior.

**Non-Goals:**

- Adding guests, roles, DNS, secrets, or other services to `tuf`.
- Refactoring `hostDefs` to derive from `site.hosts`, or extending `site-validation` to validate host entries.
- Redesigning the first-switch deployment procedure in `README.md`.
- Modifying `hp1` or `hp2` behavior.

## Decisions

### Keep the static address in the site plan as `192.168.10.13`

The site plan owns static host addressing, and `.13` is outside the router DHCP range. `.30` is only the bootstrap DHCP lease from the minimal install; it should not be recorded in the repository.

Alternative considered: keep `.30`. Rejected because the site design requires static host addresses outside the DHCP scope and `.30` was assigned dynamically.

### Use `enp4s0` as the uplink

The target's predictable interface name is `enp4s0`, not the `eno1` placeholder committed in the skeleton. The site plan entry must match the real interface so `network.nix` attaches the correct device to `br0`.

Alternative considered: rename the interface in NixOS. Rejected for this change; relying on the OS-generated name keeps the hardware/network configuration minimal and verifiable.

### Add `tuf` explicitly to `hostDefs`

`flake.nix` currently lists hosts explicitly in `hostDefs`. Adding `tuf = { };` follows the existing pattern and keeps the change small. Deriving `hostDefs` from `site.hosts` would remove duplication but is a broader refactor better done separately.

### Require an explicit empty `guests` set

Both host guest-module evaluation and runner generation expect `site.hosts.<node>.guests` to exist. An explicit empty set satisfies those reads and makes "no guests" intentional rather than an accidental missing attribute.

### Opt `tuf` out of all current roles

`nix/hosts/tuf/default.nix` imports only `../../modules/host` and `./hardware-configuration.nix`, with `system.stateVersion = "26.05"`. It does not import `app-dns.nix` or any other role. Role selection stays node-local, so adding a role later is an explicit follow-up.

### Keep generated hardware configuration unchanged

The committed hardware file is the target's generated output and matches the installed disks and CPU platform. Some initrd modules such as `sr_mod` came from installation media, but keeping the generated file intact avoids unnecessary churn and preserves target hardware facts.

### Generalize microcode wording, not behavior

`hardware.enableRedistributableFirmware = true` already activates whichever microcode line the hardware file declares. The change updates the comment in `nix/modules/host/base.nix` and wording in `docs/feature/host-baseline.md` to cover Intel and AMD instead of Intel only. No functional change is needed.

### Documentation touch-ups

Update the flake description to cover more than `hp1` and `hp2`, update the `nix/sites/home.nix` comment that assumes "both nodes", and fix the `tuf` README typo `B5500-PLUS` to `B550-PLUS`. These keep repository documentation consistent with the new host without expanding scope.

## Risks / Trade-offs

- **First switch cuts off current access** → The baseline disables root password login and the host moves from DHCP `.30` to static `.13` on `br0`; keep console access available, confirm the private key matching `nix/lib/keys.nix` before switching, and verify `networkctl`/SSH after reboot.
- **Bridge misconfiguration makes `tuf` unreachable** → Use the observed `enp4s0` uplink, rely on existing `network.nix` behavior shared with `hp1`/`hp2`, and keep the previous systemd-boot generation available for rollback.
- **Host list duplication drifts** → `tuf` must be added to both `site.hosts` and `hostDefs`; document and validate via flake evaluation. Deriving `hostDefs` from `site.hosts` remains a future cleanup.
- **Missing `guests` attribute breaks evaluation** → Include `guests = { };` and verify `nixosConfigurations.tuf` and the host package evaluate successfully.

## Migration Plan

1. Implement the repository changes and evaluate `.#tuf` and the host package with flake support enabled.
2. Copy or clone the updated repository (including `flake.lock`) to `tuf`; stage files if needed so Nix sees them, or use a `path:` flake reference.
3. Run the first switch on the target and reboot. Expect the address to move from `192.168.10.30` to `192.168.10.13` on `br0`.
4. Verify bridge addressing, uplink membership, default route, DNS through the gateway, and key-only `operator` SSH with passwordless sudo.
5. Rollback: select the previous systemd-boot generation on the console if the host is unreachable, or revert the repository change and redeploy. Existing `hp1`/`hp2` generations are unaffected.
