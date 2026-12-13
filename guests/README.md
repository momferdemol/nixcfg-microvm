# Guest definitions

A guest is host-agnostic: the same definition can be declared under either
site node. The host supplies the site plan, the guest's site entry, and the tap
name; the guest never imports a host file or references the bridge.

## Contract

Create one directory per guest:

```
guests/<name>/default.nix
```

The definition is a NixOS module that:

- imports `../../modules/guest`, which provides the key-only SSH policy, serial
  console autologin, guest packages, and the DHCP-configured LAN interface;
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

Declare the guest under the node that should run it in `sites/home.nix`:

```nix
hosts.hp1.guests.example = {
  mac = "02:00:00:00:00:21";
  # tap = "vm-example";  # optional; defaults to vm-<name>
};
```

The entry must provide a unique `mac`; `tap` is optional and defaults to
`vm-<name>`. Site validation enforces these rules at evaluation time:

- `mac` is required, uses six colon-separated hexadecimal octets, and is unique
  across every host in the site.
- The effective tap, explicit or the `vm-<name>` default, is 1 to 15
  characters, uses only letters, digits, `_`, `-`, or `.`, is unique among the
  guests on its host, and does not equal the site bridge or that host's uplink.
- The guest name is a valid DNS hostname label: 1 to 63 lowercase letters,
  digits, or hyphens, starting and ending with an alphanumeric character.

The host passes the entry to the guest as `guest`;
`modules/guest/lan.nix` declares the tap with that MAC and configures `eth0`
with DHCP. The guest obtains its address, default route, and DNS servers from
the LAN's DHCP service, so no address is recorded in this repository. The host
appends the bridge attachment to `tap-up`, so the guest module stays free of
`br0`.

The MAC is the guest's lease identity: a restarted guest presents the same MAC
and can receive the same lease. To pin a guest's address, reserve a lease for
that MAC on the DHCP server rather than adding an address to the site plan.

## Address verification

Because the address comes from a lease, find it from the guest console or the
DHCP server rather than from the repository. With serial autologin:

```bash
ip -br addr show eth0
ip route show default
cat /etc/resolv.conf
```

The `eth0` address, default route, and nameservers must match the lease the
DHCP server handed out for the guest's MAC.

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
