# Multi-node NixOS site with declarative microVMs

This repository describes a small NixOS site: physical hosts that share one
LAN, plus declarative microVM guests that run on those hosts. A single flake
defines the site plan, every host configuration, the guest inventory, and the
shared modules and roles.

## Features

- [Multi-node site definition](docs/feature/multi-node-site.md) — one plan for
  LAN facts, host addresses, shares, and the guest inventory.
- [Declarative microVM guests](docs/feature/microvm-guests.md) — host-agnostic
  guest definitions with per-node runner packages.
- [Site validation](docs/feature/site-validation.md) — fail-fast checks for
  guest MACs, taps, and hostnames.
- [Host baseline](docs/feature/host-baseline.md) — common boot, kernel,
  account, SSH, and package policy for every node.
- [Bridged host networking](docs/feature/bridged-host-network.md) — a
  systemd-networkd bridge shared by the host and guest taps.
- [Node-local DNS resolver](docs/feature/dns-resolver.md) — a configurable
  unbound role with DNSSEC and local zones.
- [On-demand NFS fileshare mounts](docs/feature/nfs-fileshare.md) — read-only
  automounted exports with one shared policy.
- [Guest baseline](docs/feature/guest-baseline.md) — the host-agnostic guest
  envelope.
- [Jellyfin media guest](docs/feature/jellyfin-guest.md) — a software-transcoding
  media server with a read-only NFS library.
- [FreshRSS guest](docs/feature/freshrss-guest.md) — an RSS reader on TCP 5000
  with SQLite state and agenix-backed form login.
- [Karakeep guest](docs/feature/karakeep-guest.md) — a bookmark manager with
  Meilisearch and headless-browser archiving on TCP 3000 with generated
  persistent secrets.
- [Edge proxy](docs/feature/edge-proxy.md) — a two-node HA reverse proxy and
  DNS entry point for `app.d35c.net` with wildcard TLS and a floating VIP.
- [Key-only administrative access](docs/feature/administrative-access.md) — one
  public key list for hosts and guests.

## Flake outputs

- `.#<node>` — the NixOS configuration for each host declared in the site plan.
- `.#<node>-<guest>-runner` — a runner package for each declared guest. A node
  with an empty guest inventory produces no runner.

## Layout

```
flake.nix                 # inputs, host definitions, generated guest runners
flake.lock                # pinned nixpkgs and microvm.nix
nix/
  sites/home.nix          # site plan: LAN facts, host entries, guest inventory
  lib/keys.nix            # administrative public keys
  hosts/<node>/           # hardware and node-specific configuration
  modules/host/           # common host modules
  modules/guest/          # host-agnostic guest modules
  guests/<guest>/         # guest definitions, one directory per guest
  roles/                  # reusable host or guest roles
  secrets/                # agenix rules, encrypted secrets, and bootstrap docs
docs/feature/             # one page per capability
docs/explainer/           # background and design rationale
openspec/                 # spec-driven change records
```

## Documentation

`docs/feature/` describes what the repository can do, with one file per
feature. `docs/explainer/` covers the background and design rationale behind
those features; it is explanatory material, not a set of instructions. The
guest definition contract lives in [`nix/guests/README.md`](nix/guests/README.md).

## Installing a host

This repository configures NixOS after a base system exists; it does not
partition or format disks. Install a base NixOS system on the target first (its
generated configuration is replaced by this flake), then apply the flake. Keep
a monitor and keyboard, or a serial console, attached for the first switch.

### 1. Declare the host

Skip this step for a host that is already in the site plan. For a new host:

1. Add an entry under `hosts` in `nix/sites/home.nix` with a unique static
   `address`, the `uplink` interface, and an empty `guests` set. The address
   must be outside the router's DHCP pool.
2. Add the node name to `hostDefs` in `flake.nix`.
3. Create `nix/hosts/<node>/default.nix` importing `../../modules/host` and the
   node's hardware file, and set `system.stateVersion` to the release the host
   was installed at; do not change it on later updates. The node configuration
   is the whole `nix/hosts/<node>/` directory; there is no separate
   `configuration.nix`.

Make sure the administrative public key you will use is in `nix/lib/keys.nix`
before the first switch.

### 2. Copy the repository and generate the hardware file

Copy the repository, including `flake.lock`, to the target, for example to
`/etc/nixos`, and run the remaining commands from the repository root. The
final static address and sshd do not exist until the first switch, so copy the
repository to the base system's current address or use removable media. Set the
names from the site plan for the commands below:

```bash
NODE=your-node       # key in hostDefs and nix/hosts/
BRIDGE=your-bridge   # site bridge
UPLINK=your-uplink   # node uplink
ADDRESS=your-address # node static address
```

Generate the hardware file on the target and write it into the node directory:

```bash
sudo nixos-generate-config --show-hardware-config \
  > "nix/hosts/$NODE/hardware-configuration.nix"
```

Replace any committed placeholder. The placeholder intentionally fails
evaluation until it is replaced.

If the checkout is a git repository, Nix only sees tracked files. Stage the
changes before switching:

```bash
git add -A
```

Alternatively, use a path flake: for an untracked or non-git copy, set the
flake reference to `path:.#$NODE` in the switch command.

### 3. First switch

Switch and reboot:

```bash
sudo nixos-rebuild switch --flake ".#$NODE" \
  --option experimental-features 'nix-command flakes'
sudo reboot
```

The reboot is required: the first switch changes the kernel, moves the host
address from the uplink to the bridge, and starts systemd-networkd. If the
bridge does not come up, the host is unreachable over the network. After the
first switch, flakes are enabled persistently by the host baseline.

### 4. Verify

```bash
ip -br addr show "$BRIDGE"          # site address
networkctl status "$BRIDGE"         # configured, uplink attached
ip -br addr show "$UPLINK"          # up, no IPv4 address
ip route show default               # via the site gateway
getent hosts cache.nixos.org        # DNS through the gateway
ssh operator@"$ADDRESS" 'sudo -n true && echo sudo-ok'
```

If the host enables the DNS role, also check `systemctl status unbound` and
that it listens on port 53.

### Recovery

Each switch creates a generation, and systemd-boot keeps the previous ten. If
the host is unreachable, log in on the console and boot the previous generation
from the boot menu, or inspect `networkctl status "$BRIDGE"` and
`journalctl -u systemd-networkd`. Guest volumes under `/var/lib/microvms/` are
outside generations, so a rollback reuses them.
