# Multi-node NixOS site with declarative microvms

This repository defines a small site of two HP NixOS nodes, `hp1` and
`hp2`, sharing one LAN. hp1 is the active host; hp2 is defined but not
deployed. The guest inventory starts empty. Flake outputs:

- `.#hp1` — the active NixOS host configuration.
- `.#hp2` — the second NixOS host configuration, pending its hardware file.
- `.#<node>-<guest>-runner` — a guest runner for each declared guest. No runner
  exists while the guest inventory is empty.

## Layout

```
flake.nix                 # inputs + hostDefs + generated guest runners
flake.lock                # pinned nixpkgs and microvm.nix
sites/home.nix            # shared LAN and static host address plan
lib/keys.nix              # administrative public keys for hosts and guests
hosts/hp1/              # hp1 hardware and node-specific configuration
hosts/hp2/              # hp2 hardware and node-specific configuration
modules/host/             # common host modules
modules/guest/            # host-agnostic guest modules
guests/                   # guest definitions, one directory per guest
roles/dns.nix             # node-local DNS role
```

The site plan assigns hp1 `192.168.10.11`, hp2 `192.168.10.16`, and leaves
the guest maps under both hosts empty.

## Site plan

`sites/home.nix` is the single source of LAN facts and static host addresses:

```nix
{
  lan = "192.168.10.0/24";
  prefixLength = 24;
  gateway = "192.168.10.1";
  bridge = "br0";
  app = "192.168.10.12";
  dev = "192.168.10.17";

  nas = "192.168.10.14";
  shares = {
    video = "/mnt/media/video";
  };

  hosts = {
    hp1 = { address = "192.168.10.11"; uplink = "eno1"; guests = { }; };
    hp2 = { address = "192.168.10.16"; uplink = "eno1"; guests = { }; };
  };
}
```

Both nodes share one L2 segment, so host addresses must be unique. Guests take
their address from the LAN's DHCP service, so guest addresses are not part of
this plan. `nas` is the LAN NFS server and `shares` maps an export name to the
path it publishes. The flake passes this attrset and the node name to every host
as `specialArgs`.

## What is configured

Common host modules live under `modules/host/`:

- `base.nix` — systemd-boot, `linuxPackages_latest`, redistributable firmware,
  flakes, hostname from `nodeName`, the key-only `operator` account using
  `lib/keys.nix`, passwordless sudo for `wheel`, fastfetch, common packages,
  key-only sshd with root login disabled, timezone, locale, and NetworkManager
  disabled.
- `network.nix` — a `systemd-networkd` bridge `br0` carrying the node's site
  address with gateway and DNS `192.168.10.1`. The node's uplink is only a
  bridge member and holds no address of its own.
- `guests.nix` — maps `site.hosts.<node>.guests` to `microvm.vms`, passing the
  site, the guest entry, and a tap name, with the host-side bridge attach.
- `tap-attach.nix` — injected into each guest evaluation to append the bridge
  attachment to the runner's `tap-up`.

`hosts/hp1/default.nix` imports the common modules, its hardware file, and
the DNS role. It owns only `system.stateVersion` and hp1-specific role
enablement. `hosts/hp2/default.nix` has the same common imports and its own
state version, but no DNS role yet.

### DNS role

`roles/dns.nix` enables unbound as node infrastructure at the node's site
address. On hp1:

- listens on `127.0.0.1` and `192.168.10.11` over UDP and TCP;
- allows queries from `127.0.0.0/8` and `192.168.10.0/24`;
- forwards the root zone to `1.1.1.1`, `9.9.9.9`, and `208.67.222.222`;
- validates DNSSEC with a root trust anchor;
- answers `app.d35c.net` with `192.168.10.23` from a local redirect zone;
- opens `53/tcp` and `53/udp`;
- starts after `network-online.target` so it can bind the bridge address.

The host and LAN clients still resolve through `192.168.10.1`. The role sets
`services.unbound.resolveLocalQueries = false` so the nixpkgs module does not
prepend `127.0.0.1` to `networking.nameservers`; the cutover is a separate
change. This replaces the old `unbound` guest at `192.168.10.12`, which is
retired in the new generation.

### Fileshare role

`roles/fileshare.nix` mounts read-only NFS exports from the LAN NAS. It is
host-agnostic, so a host and a guest import the same file; guests already receive
`site` through `specialArgs`, so both read the server and export from the site
plan:

```nix
{
  imports = [ ../../roles/fileshare.nix ];

  roles.fileshare = {
    enable = true;
    mounts = [
      {
        server = site.nas;
        export = site.shares.video;
        mountPoint = "/mnt/video";
      }
    ];
  };
}
```

Each entry takes `server`, `export`, `mountPoint`, and optional `extraOptions`.
The role emits one `fileSystems` entry per mount with a shared policy: NFSv4
(`nfsvers=4.1`), read-only, `noatime`, and an on-demand automount with a
300-second idle timeout and a 15-second mount timeout. Nothing mounts at boot, so
a powered-off NAS does not delay a host or guest and leaves no failed unit; the
first access mounts the share, and a later access remounts it after an idle
release. `extraOptions` appends to the policy but cannot replace it.

The NAS serves NFSv4 only, so a consumer needs no rpcbind, no `rpc.statd`, and no
inbound firewall ports; the kernel NFS client module follows from the mount
entry. NFSv4 also has no mountd discovery: `showmount -e` does not list the
exports, so verify a share by mounting it and reading a file as the consuming
user.

No consumer enables the role yet. The first intended consumer is a media-server
guest that has not been declared; hp1 has no host use for `video`. The site
publishes one share (`video`); `audio` and `files` join `shares` when those
exports exist, and each consumer then mounts the share it needs.

### Guest framework

`modules/guest/` provides a host-agnostic envelope: key-only root SSH with the
host key under `/var/lib/ssh/`, serial root autologin, `dig` and `fastfetch`,
firewall port 22, and an `eth0` configured by DHCP. A guest imports
`../../modules/guest` and sets microvm resources and `system.stateVersion`.

Declare a guest under a node in `sites/home.nix` with a `mac`; the optional
`tap` defaults to `vm-<name>`. The guest takes its address, default route, and
DNS servers from the LAN's DHCP service and never references `br0` or a
node-specific file. Each declared guest produces `.#<node>-<guest>-runner`.
The inventory is empty, so no `microvm.vms` entry and no runner package exists
yet. See `guests/README.md` for the full contract and the
`guests/<name>/default.nix` convention.

## Before the first hp1 switch

1. Make sure `192.168.10.11` is outside the router's DHCP pool, and keep a
   monitor and keyboard (or serial console) attached for the first switch. The
   switch replaces the network stack and moves the system to `nixos-unstable`.
   It also moves the host address from the uplink to `br0`, so the uplink loses
   its address; if the bridge fails to come up the host is unreachable over
   SSH. The previous generation stays in the boot menu, so a bad switch is
   recoverable from the console.
2. Copy the repository to the HP, including `flake.lock`. The static address
   and sshd do not exist until the first switch, so copy it on removable media
   or over the network to whatever address the fresh install currently has;
   place it at `/etc/nixos`. The node configuration is now the whole
   `hosts/hp1/` directory; there is no separate `configuration.nix`.
3. On the host, confirm the flake resolves `.#hp1`:

   ```bash
   sudo nix --extra-experimental-features 'nix-command flakes' flake show
   sudo nix --extra-experimental-features 'nix-command flakes' eval --raw .#nixosConfigurations.hp1.config.networking.hostName
   ```

   The second command must print `hp1`.

### Flakes and git

If `/etc/nixos` is a git checkout, Nix only sees **tracked** files. Either stage
everything first:

```bash
git add -A
```

or bypass the git filter with a path flake:

```bash
sudo nixos-rebuild switch --flake 'path:.#hp1' --option experimental-features 'nix-command flakes'
```

The `path:.` form also works for a plain copy that is not a git checkout.

## First hp1 switch and reboot

```bash
sudo nixos-rebuild switch --flake .#hp1 --option experimental-features 'nix-command flakes'
sudo reboot
```

`--option experimental-features 'nix-command flakes'` is only needed if flakes
are not already enabled; after the first switch, `modules/host/base.nix`
enables them persistently.

The reboot is required: the kernel changes to `linuxPackages_latest`, the
network stack becomes `systemd-networkd`, and unbound starts after the network.

After the reboot, verify:

```bash
ip -br addr show br0               # 192.168.10.11/24
networkctl status br0              # configured; eno1 attached
ip -br addr show eno1              # UP with no IPv4 address
ip -d link show eno1               # master br0
ip route show default              # via 192.168.10.1
getent hosts cache.nixos.org       # DNS through 192.168.10.1
systemctl status unbound           # active (running)
ss -lntup | grep ':53 '            # unbound on 127.0.0.1 and 192.168.10.11
```

If `br0` did not come up, log in on the console and either inspect
`networkctl status br0` / `journalctl -u systemd-networkd` or boot the
previous generation from the systemd-boot menu.

From another machine with the `operator` key:

```bash
ssh operator@192.168.10.11 'sudo -n true && echo sudo-ok'
```

## DNS verification

The node resolver is staged and nothing uses it yet: the hp1 host and LAN
clients still resolve through `192.168.10.1`. From hp1 or another machine on
`192.168.10.0/24` with `dig`, query the node directly:

```bash
dig @192.168.10.11 example.com        # UDP, forwarded to the three upstreams
dig +tcp @192.168.10.11 example.com   # same query over TCP
dig @192.168.10.11 app.d35c.net       # 192.168.10.23 from the local zone
dig @192.168.10.11 dnssec-failed.org  # status: SERVFAIL
ssh operator@192.168.10.11 'dig @127.0.0.1 example.com'
```

Public-name lookups need `br0` to have an uplink. `app.d35c.net` is answered
from the local redirect zone whether or not an uplink exists. DNSSEC is
validated with the root trust anchor, so a name with a broken signature
returns SERVFAIL instead of an unvalidated answer.

The host's configured resolver remains `192.168.10.1`:

```bash
resolvectl status | grep -A2 'Current DNS'
nix eval --raw .#nixosConfigurations.hp1.config.networking.nameservers
```

The router's DHCP configuration is untouched. The old unbound guest at
`192.168.10.12` no longer exists in this generation; a rollback to the
previous generation restores it.

## Guest framework

No guest is declared, so hp1 runs no `microvm@` service and exposes no
runner package. Add the first guest when a workload exists:

1. Create `guests/<name>/default.nix` importing `../../modules/guest` and
   setting microvm resources and `system.stateVersion`.
2. Add `<name>` under `hosts.hp1.guests` in `sites/home.nix` with a `mac` and
   optionally a `tap`; the guest gets its address, default route, and DNS from
   the LAN's DHCP service.
3. Build or run `.#hp1-<name>-runner`.
4. Read the lease from the guest (`ip -br addr show eth0`) or the DHCP server to
   learn the guest's address.

The same guest definition can be declared under hp2 with a different site
entry and becomes `.#hp2-<name>-runner`. `guests/README.md` documents the
entry fields, the tap default, and the runner contract.

## hp2: defined but not deployed

`hosts/hp2/default.nix` imports the common host modules and its own
`system.stateVersion`. Its hardware file must be generated on that machine;
the committed placeholder fails loudly until it is replaced. hp1 evaluation
is lazy and is not blocked by the placeholder.

After the hardware file exists, the only remaining deployment action is:

```bash
sudo nixos-rebuild switch --flake .#hp2 --option experimental-features 'nix-command flakes'
```

hp2 uses `192.168.10.16` and its own uplink from the site plan. The DNS role
is disabled there. To serve DNS from hp2 later, add the equivalent
`roles.dns` block from `hosts/hp1/default.nix` with
`interfaces = [ "127.0.0.1" site.hosts.${nodeName}.address ]`; the site entry
makes it answer on `.13`. Do not enable it on both nodes unless both should
answer the same local zone.

## Rollback

Each rebuild creates a new generation, and the previous ten are kept by
systemd-boot:

```bash
sudo nixos-rebuild list-generations
sudo nixos-rebuild switch --rollback
```

If the host is unreachable, select the previous generation from the
systemd-boot menu at boot. A generation from before this change restores the
old `unbound` guest and its `192.168.10.12` endpoint. The old guest's
`var.img` remains under `/var/lib/microvms/unbound/`; the new generation does
not delete it, so rollback can reuse the guest and its SSH host key.

## Current boundaries

- hp1 is the only deployment target. hp2 is defined but not switched.
- DNS runs on the node at `192.168.10.11`; the host and LAN clients still use
  `192.168.10.1` until a separate cutover.
- The guest inventory is empty. The guest framework is scaffolded and
  exercised by the site entry and `guests/<name>/default.nix` contract.
- Guests depend on the LAN's DHCP service for an address, default route, and
  DNS; no guest address is recorded in this repository.
- There is no in-guest Nix: a future guest has no writable store overlay and no
  host `/nix/store` share.
- `/var` is the only persistent guest path. Sharing `/nix/store` with a guest
  is deferred to a later change.
