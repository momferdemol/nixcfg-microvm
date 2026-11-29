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
  console autologin, guest packages, and the static LAN interface;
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
        size = 64;
      }
    ];
  };

  system.stateVersion = "26.05";
}
```

## Site entry

Declare the guest under the node that should run it in `sites/home.nix`:

```nix
hosts.hp600.guests.example = {
  address = "192.168.10.21";
  mac = "02:00:00:00:00:21";
  # tap = "vm-example";  # optional; defaults to vm-<name>
};
```

The entry must provide a unique `address` and `mac`. The host passes it to the
guest as `guest`; `modules/guest/lan.nix` configures `eth0` with that address,
the site prefix, gateway, and DNS, and declares the tap. The host appends the
bridge attachment to `tap-up`, so the guest module stays free of `br0`.

## Runner package

Every declared guest produces a flake package named:

```
.#<node>-<guest>-runner
```

For example, after declaring `example` under `hp600`:

```bash
nix build .#hp600-example-runner
```

The runner embeds the node's site data and the guest's address and MAC, so the
same guest definition declared under `hp601` builds
`.#hp601-example-runner` with hp601's site entry. The guest inventory currently
starts empty, so no runner package exists until the first guest is declared.
