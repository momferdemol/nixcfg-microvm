# Declarative microVM guests

## What it provides

Guests are declared in the site plan under the node that should run them and
defined once as a NixOS module under `nix/guests/<name>/default.nix`.

- The host turns every guest entry into a `microvm.vms` entry.
- The guest definition is host-agnostic: it imports `nix/modules/guest` and sets
  microvm resources and `system.stateVersion`.
- Every declared guest produces a flake package
  `.#<node>-<guest>-runner`, built from that guest's `microvm.declaredRunner`.
- The same definition can be declared under another node with a different site
  entry and becomes that node's runner.

## Behaviour

The host supplies the site plan, the node name, the guest's entry, and the tap
name as `specialArgs`. A guest entry must provide a unique `mac`; `tap`
defaults to `vm-<name>`. The guest declares a tap interface with that MAC, and
the host injects `nix/modules/host/tap-attach.nix`, which appends the bridge
attachment to the runner's `tap-up` script. The guest never references the
bridge or a host file.

The tap interface unit waits for `network-online.target`, so the bridge exists
before the tap is attached. A guest entry uses DHCP by default; an optional
fixed IPv4 `address` instead configures `eth0` statically with the site's
prefix length, gateway, and gateway DNS, without a DHCP lease.

## Scope

The guest envelope is networking-neutral between DHCP and an optional fixed
IPv4 address for addresses outside the DHCP scope. Persistent state is limited
to the guest's `/var` volume; there is no writable store overlay and no shared
host `/nix/store` yet. An empty guest inventory produces no `microvm.vms` entry
and no runner package.
