# The guest model

A guest is a NixOS system that runs under a hypervisor on a host. The
repository treats the guest definition and the host that runs it as separate
concerns, joined only by the site plan.

## Host and guest responsibilities

The host owns everything that is specific to the machine: the bridge, the tap
attachment, the guest inventory, and the site data. The guest owns only its own
operating system: packages, services, resources, and persistent volumes.

This split is what lets one guest definition run on either node. The guest
module reads a small `guest` entry from the host and declares a tap with the
entry's MAC. The entry defaults to DHCP; an optional `address` in the entry
tells the guest module to configure a fixed IPv4 address using the site's
prefix length, gateway, and DNS. It never imports a host file, names a bridge,
or hard-codes a node name. When a guest needs node-specific site data, the host
also injects `nodeName`, and the guest indexes the shared site plan with it,
such as `site.app.proxies.${nodeName}`. The host, in turn, does not know how
the guest configures its services.

## Why the host injects the tap attachment

The guest describes the tap; the host attaches it to the bridge. The attachment
lives in a host-injected module that appends an `ip link` command to the
runner's `tap-up` script. Keeping it out of the guest avoids a guest module
that depends on host topology, and it keeps the bridge name in one place.

The attachment also has an ordering requirement: the bridge must exist before
the tap joins it. The host therefore extends the tap interface unit to wait for
`network-online.target` instead of generating a standalone unit that would
replace the microvm template's own start command.

## Persistence and identity

Guests are disposable by default, with one exception: a `/var` volume. That
volume carries the SSH host key, so a rebuilt or restarted guest keeps the same
identity instead of presenting a new key and triggering host-key warnings.
Other guest state is not expected to survive replacement.

There is intentionally no writable Nix store overlay and no shared host store.
A guest cannot install packages at runtime, and it does not depend on the
host's store layout. Sharing the store is a separate design problem because it
couples the guest's lifetime to the host's garbage collection.

## Access and observability

Every guest has two independent ways in. The serial console autologins root, so
a first boot is inspectable even when networking is broken. SSH accepts only
the administrative keys, so normal access does not depend on a password. The
two paths serve different failure modes: the console works without the network,
and SSH works without a console.

## Runner packages

A runner is the guest's declared runner wrapped as a flake package named after
the node and guest. It embeds the site data, the node name, and the guest's MAC
and tap, so the same guest definition declared under two nodes yields two
distinct, self-contained runners. The runner is the deployment unit for a guest; the host
configuration is the deployment unit for the node.
