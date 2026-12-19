# Guest definitions

A guest is host-agnostic: the same definition can be declared under either
site node. The host supplies the site plan, the node name, the guest's site
entry, and the tap name; the guest never imports a host file or references the
bridge.

## Contract

Create one directory per guest:

```
nix/guests/<name>/default.nix
```

The definition is a NixOS module that:

- imports `../../modules/guest`, which provides the key-only SSH policy, serial
  console autologin, guest packages, and the DHCP-or-fixed LAN interface;
- sets microvm resources such as `microvm.hypervisor`, `vcpu`, `mem`, and any
  persistent volumes;
- sets `system.stateVersion`;
- optionally imports a role module.

Example skeleton:

```nix
{
  imports = [ ../../modules/guest ];

  microvm = {
    hypervisor = "qemu";
    vcpu = 1;
    mem = 512;
    volumes = [
      {
        mountPoint = "/var";
        image = "var.img";
        size = 65536; # volume size in MiB (64 GiB)
      }
    ];
  };

  system.stateVersion = "26.05";
}
```

## Site entry

Declare the guest under the node that should run it in `nix/sites/home.nix`:

```nix
hosts.hp1.guests.example = {
  mac = "02:00:00:00:00:21";
  # tap = "vm-example";  # optional; defaults to vm-<name>
  # address = "192.168.10.18";  # optional fixed IPv4; omitted means DHCP
};
```

The entry must provide a unique `mac`; `tap` is optional and defaults to
`vm-<name>`. Site validation enforces these rules at evaluation time:

- `mac` is required, uses six colon-separated hexadecimal octets, and is unique
  across every host in the site.
- `address` is optional; when present it must be a dotted-quad IPv4 address,
  unique across all guests, and not equal the site gateway, a host address, or
  the app VIP.
- The effective tap, explicit or the `vm-<name>` default, is 1 to 15
  characters, uses only letters, digits, `_`, `-`, or `.`, is unique among the
  guests on its host, and does not equal the site bridge or that host's uplink.
- The guest name is a valid DNS hostname label: 1 to 63 lowercase letters,
  digits, or hyphens, starting and ending with an alphanumeric character.

The host passes the entry to the guest as `guest`, the site plan as `site`, and
the running node's name as `nodeName`. `nix/modules/guest/lan.nix` declares the tap
with that MAC and configures `eth0`. Without `address`, the guest obtains its
address, default route, and DNS servers from the LAN's DHCP service. With
`address`, the guest uses that fixed address with the site's `prefixLength`,
`site.gateway` as default route, and `site.gateway` as DNS; DHCP is disabled,
so the address must be outside the router DHCP scope or otherwise not issued to
another device. The host appends the bridge attachment to `tap-up`, so the
guest module stays free of `br0`.

A guest that needs node-specific site data reads it from `site` using
`nodeName`, for example `site.app.proxies.${nodeName}`. The host injects both
values, so the guest definition remains the same file under every node and
still never names a host file or assumes which node it runs on.

For a DHCP guest, the MAC is its lease identity: a restarted guest presents the
same MAC and can receive the same lease. To pin a DHCP guest's lease, reserve
it for that MAC on the DHCP server rather than adding an address to the site
plan. To give a guest a fixed address, declare `address` in its site entry; this
is appropriate for addresses outside the DHCP scope, such as the edge proxy
management addresses.

## Address verification

For a DHCP guest, find the address from the guest console or the DHCP server
rather than from the repository; the `eth0` address, default route, and
nameservers must match the lease the DHCP server handed out for the guest's
MAC. For a fixed-address guest, `eth0` must show the site entry's address with
the site prefix length and the default route/DNS from the site gateway. With
serial autologin:

```bash
ip -br addr show eth0
ip route show default
cat /etc/resolv.conf
```

## Runner package

Every declared guest produces a flake package named:

```
.#<node>-<guest>-runner
```

For example, after declaring `example` under `hp1`:

```bash
nix build .#hp1-example-runner
```

The runner embeds the node's site data and the guest's MAC and tap, so the
same guest definition declared under `hp2` builds
`.#hp2-example-runner` with hp2's site entry. The `jellyfin` guest is declared
under `hp1`, so `nix build .#hp1-jellyfin-runner` builds its runner.
