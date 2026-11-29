# Design

## Context

See `proposal.md` for motivation and `specs/` for the behavior contract.

The current repository has one host directory, `hosts/hp600`, and one guest, `guests/unbound.nix`. Host networking (`br0`, `eno1`, the static address) lives in `hosts/hp600/microvm.nix`, the DNS service is inside the guest, and the guest hardcodes the host bridge in `microvm.binScripts.tap-up`.

Constraints that shape the approach:

- Both HP nodes share one LAN, so all host and guest addresses must be unique.
- hp600 is the only deployment target now; hp601 must be defined and deployable without common-code changes.
- DNS runs on the node, not in a guest, and keeps the three upstreams `1.1.1.1`, `9.9.9.9`, and `208.67.222.222`.
- The guest framework is scaffolded now but the guest inventory is empty.
- microvm.nix is pinned at `430a46d03ef15f1b8b715fafa85f21847960b783`; at that revision `microvm.vms.<name>` supports `specialArgs` and `extraModules`, and `extraModules` are merged into the guest evaluation.

## Goals / Non-Goals

**Goals:**

- One site plan as the single source of LAN, node, and guest addresses.
- Common host policy with per-node hardware, identity, and optional roles.
- A node-local DNS role that is reusable without a microvm dependency.
- A host-agnostic guest contract that works on either node and is exercised by a small scaffold, even with no guest declared.
- hp600 deployable now; hp601 defined but not switched.

**Non-Goals:**

- Cutting over the router, DHCP, host resolver, or LAN clients from `192.168.10.1`.
- Live migration, shared guest storage, or clustering the two nodes.
- A second DNS implementation or a DNS guest.
- Generating hp601's real hardware file without access to that machine.
- New flake frameworks or dependencies such as flake-parts.
- Changing guest SSH policy, serial console, or `/var` persistence semantics.

## Decisions

### Site plan as pure data

`sites/home.nix` is a plain attrset passed to every host through `specialArgs`:

```nix
{
  lan = "192.168.10.0/24";
  prefixLength = 24;
  gateway = "192.168.10.1";
  bridge = "br0";
  app = "192.168.10.23";

  hosts = {
    hp600 = { address = "192.168.10.11"; uplink = "eno1"; guests = {}; };
    hp601 = { address = "192.168.10.13"; uplink = "eno1"; guests = {}; };
  };
}
```

The host network module, the DNS role enablement, and every guest read from this one object. A guest entry carries `address` and `mac`, and may carry resource overrides.

Rationale: both nodes are on the same L2. Duplicating `192.168.10.0/24`, the gateway, or the bridge in two host directories would make collision and drift likely. A shared plan makes the uniqueness rule visible in one place.

Alternative considered: keep a `network.nix` per host. Rejected because it duplicates the site facts and makes hp601's address a second source of truth.

### Common host modules plus node directories

```
modules/host/
  default.nix      # imports base, network, guests
  base.nix         # boot, users, sshd, packages, timezone, locale
  network.nix      # systemd-networkd bridge, uplink, node address
  guests.nix       # site guests -> microvm.vms
  tap-attach.nix   # host-side bridge attach injected into guest eval
hosts/hp600/
  default.nix      # imports modules/host, hardware, roles/dns
  hardware-configuration.nix
hosts/hp601/
  default.nix      # imports modules/host, hardware
  hardware-configuration.nix
```

The flake's `mkHost` adds `microvm.nixosModules.host`, passes `site` and `nodeName` through `specialArgs`, and imports `hosts/<node>`. The host directory owns only its hardware file, `system.stateVersion`, and node-specific role enablement. `modules/host/base.nix` must not hardcode `hp600`, `.11`, `eno1`, or `br0`.

Rationale: this is the "common configuration and node specific configuration" split. Adding a node is a site entry, a host directory, and a generated hardware file.

Alternative considered: a `hosts/common/` directory instead of `modules/host/`. That is equivalent; `modules/` was chosen because the host files are reusable NixOS modules, not a host manifest.

### DNS as a node role

`roles/dns.nix` exposes `roles.dns.*`:

```nix
options.roles.dns = {
  enable = lib.mkEnableOption "LAN DNS role";
  interfaces = [ "127.0.0.1" ];       # plus the node's site address
  allowedClients = [ "127.0.0.0/8" ]; # plus the site LAN
  forwarders = [ "1.1.1.1" "9.9.9.9" "208.67.222.222" ];
  privateDomains = [];                # app.d35c.net
  localZones = [];                    # app.d35c.net. redirect
  localData = [];                     # app.d35c.net. A ...
  useAsSystemResolver = false;        # staged cutover
};
```

The role enables `services.unbound` with `enableRootTrustAnchor = true`, maps `allowedClients` to `access-control`, uses one root `forward-zone` with the three forwarders, and opens `53/tcp` and `53/udp`. It adds `wants`/`after = [ "network-online.target" ]` to `systemd.services.unbound` so the bridge address exists before unbound binds it. It sets `services.unbound.resolveLocalQueries = cfg.useAsSystemResolver`; the default is false because the nixpkgs unbound module otherwise prepends `127.0.0.1` to `networking.nameservers` and silently cuts the node over to its own resolver.

hp600 enables it in `hosts/hp600/default.nix`:

```nix
roles.dns = {
  enable = true;
  interfaces = [ "127.0.0.1" site.hosts.${nodeName}.address ];
  allowedClients = [ "127.0.0.0/8" site.lan ];
  privateDomains = [ "app.d35c.net" ];
  localZones = [ "app.d35c.net. redirect" ];
  localData = [ ''"app.d35c.net. A ${site.app}"'' ];
};
```

hp601 does not enable the role yet; adding the same block makes it serve `.13`.

Rationale: DNS is node infrastructure with a stable address and firewall policy. A role module keeps it reusable and testable, and leaves the guest framework free of a hardcoded service. Binding explicit addresses also avoids a conflict with the systemd-resolved stub on `127.0.0.53`.

Alternative considered: keep unbound in the guest. Rejected by the user's decision and because the old `.12` endpoint and guest lifecycle add no value for a node service.

### Staged DNS cutover

The node serves at `.11`, but `services.unbound.resolveLocalQueries = false` keeps `networking.nameservers` on the host at `192.168.10.1`, and router DHCP remains unchanged. `dig @192.168.10.11` is the verification path. A later change flips the host and clients and sets `useAsSystemResolver = true`.

Rationale: the network change and the resolver cutover are independently reversible. If unbound has a problem, the host and LAN still resolve through `.1`.

Alternative considered: cut over in the same change. Rejected because it would require router/DHCP changes and make the first switch harder to roll back. Leaving the nixpkgs `resolveLocalQueries` default enabled would also cut the host over implicitly; the role must disable it explicitly.

### Host-agnostic guest contract

The host passes only:

```nix
specialArgs = {
  site = <site plan>;
  guest = <site guest entry plus name>;
  tap = "vm-<name>";
};
extraModules = [ ./tap-attach.nix ];
```

`tap-attach.nix` is evaluated inside the guest and appends:

```nix
microvm.binScripts.tap-up = lib.mkAfter ''
  ${pkgs.iproute2}/bin/ip link set dev ${tap} master ${site.bridge}
'';
```

The guest's `modules/guest/lan.nix` declares the tap and static `eth0` from `site`, `guest`, and `tap`, but never sees `br0`, `nodeName`, or a host file. The host's `modules/host/guests.nix` maps `site.hosts.${nodeName}.guests` to `microvm.vms`, computes `tap = guest.tap or "vm-${name}"`, and creates the `microvm-tap-interfaces@<name>` ordering drop-in.

Rationale: this is the cleanest reading of "guests can run on both nodes without dependency on host configuration." The bridge is a host property; the guest should only know it has a tap. The tap name and site entry are identity/network data, not host configuration.

Alternative considered: pass `bridge` to the guest and keep the attach in `modules/guest/lan.nix`. Simpler, and still host-agnostic if the bridge is a parameter, but it leaves host topology in the guest module. The injected `extraModules` approach keeps the boundary sharper.

Alternative considered: qemu `type = "bridge"` with `qemu-bridge-helper`. Rejected: it adds a helper, a bridge configuration file, and a qemu sandbox exception for no behavioral gain over a managed tap.

### Empty guest inventory with a real scaffold

`site.hosts.<node>.guests` starts as `{}`. `modules/guest/{default,base,lan}.nix` and `modules/host/{guests,tap-attach}.nix` are present, and `guests/README.md` documents the contract:

- a guest is `guests/<name>/default.nix`;
- it imports `../../modules/guest` and optionally roles;
- it sets microvm resources, hostname, and `system.stateVersion`;
- the site entry supplies address and MAC;
- the runner is `<node>-<guest>-runner`.

No `guests/<name>/` exists yet. The host's guest map and runner generation both iterate the site map, so an empty map produces no VMs and no packages.

Rationale: the user wants the framework scaffolded, but an example guest would be dead workload. This keeps the contract executable without inventing a VM.

### Runner generation

The flake keeps a local helper:

```nix
mkRunner = host: guest: host.config.microvm.vms.${guest}.config.config.microvm.declaredRunner;
```

Packages are derived from the site guest inventory and named `<node>-<guest>-runner`. With an empty inventory the package set is empty. `.#unbound-runner` is removed; it described a guest that no longer exists.

Rationale: the nested `config.config` path is a microvm.nix evaluation detail. Naming runners by node and guest avoids collisions when the same guest is declared on both nodes.

### hp601 is defined, hp600 is deployed

Both `nixosConfigurations.hp600` and `nixosConfigurations.hp601` exist. hp600 is the only target switched in this change. hp601's hardware file must be generated on that machine; the host directory and site entry are ready. The design assumes hp601's file is either committed from the machine or replaced by a placeholder that fails loudly until generated. hp600 evaluation is lazy and does not force hp601's configuration, so the active node is not blocked while the file is pending.

## Risks / Trade-offs

- **The DNS endpoint changes from `.12` to `.11`** → keep the cutover staged, document the new `dig @192.168.10.11` command, and keep the previous generation available. The old guest and its `.12` address disappear from the new generation.
- **NixOS unbound silently changes the host resolver** → set `services.unbound.resolveLocalQueries = false` in the role and verify `networking.nameservers`/`resolvectl status` still show `192.168.10.1` after the switch.
- **unbound binds the bridge address before `br0` is configured** → order `systemd.services.unbound` after `network-online.target` and verify after reboot with `systemctl status unbound` and `ss -lntup`.
- **A shared site plan makes an address or MAC duplicate easy** → keep host and guest entries explicit, leave `.12`/`.14` free until assigned, and consider a small uniqueness assertion in the site file or a check.
- **hp601 hardware is not hp600 hardware** → generate `hardware-configuration.nix` on hp601; do not copy disk UUIDs or the uplink name. The site entry's `uplink` is the per-node override.
- **hp601's placeholder hardware file breaks flake-wide evaluation** → treat hp601 as an explicit deployment step; regenerate the file before running `nix flake check` or `nixos-rebuild --flake .#hp601`. hp600-only rebuilds remain lazy.
- **The guest framework has no consumer yet** → keep the contract in `guests/README.md`, add the first guest behind the same site entry, and avoid extra abstraction until that guest exists.
- **Two resolvers on one LAN could confuse clients** → enable `roles.dns` on hp601 only when intended; both nodes answer the same local zone, so clients can use either.
- **Rolling back after removing the old guest** → the previous generation still contains the unbound guest and its `var.img`; the new generation leaves `/var/lib/microvms/unbound` untouched. If rollback is needed, the old service and `.12` return.
- **`private-domain`/`local-zone` behavior with DNSSEC** → keep the current unbound settings in the role and test `app.d35c.net` plus `dnssec-failed.org` after the switch.

## Migration Plan

1. Add `sites/home.nix` and `lib/keys.nix`; add `modules/host/` and refactor hp600 to import the common modules. Preserve the existing bootloader, user, SSH, package, and timezone settings.
2. Add `roles/dns.nix`, enable it on hp600, and remove the unbound guest and `.#unbound-runner`. Keep the host and LAN resolver at `192.168.10.1`.
3. Add `modules/guest/`, `modules/host/guests.nix`, `tap-attach.nix`, and `guests/README.md`; leave every site `guests` map empty.
4. Add `hosts/hp601/` and its site entry. Generate hp601's hardware file on that machine before first use; until then use a placeholder that fails loudly.
5. Evaluate hp600 and, when its hardware file exists, hp601. Confirm hp600's network, SSH, and firewall values are unchanged except for the new DNS role, and that no guest runner exists.
6. Switch hp600 with console access. Verify `.11` on `br0`, `dig @192.168.10.11` over UDP/TCP, `app.d35c.net`, `dnssec-failed.org` returning SERVFAIL, and the host's `resolvectl status` still showing `.1`. Confirm `.12` is no longer an unbound endpoint.
7. Do not switch hp601. Later, generate its hardware file, switch it, and optionally enable the same `roles.dns` block for `.13`.
8. Roll back with `nixos-rebuild switch --rollback` or the systemd-boot menu if host access or DNS fails. The previous generation restores the unbound guest and `.12`.

## Open Questions

- hp601's actual hardware file, uplink name, and `system.stateVersion` are unknown until that machine is prepared. They do not change the approach or task breakdown.
- Whether hp601 should also run `roles.dns` immediately is a deployment choice; the role is ready.
- Whether to cut over the host and LAN clients to `.11` is deliberately a separate change.
