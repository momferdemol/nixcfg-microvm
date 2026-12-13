# Site topology and addressing

The repository describes one LAN shared by physical hosts and their guests.
The design keeps that segment simple: a single bridge on each host joins the
wired uplink and the guest taps, so every participant sees the same broadcast
domain.

## Why one shared segment

A flat L2 segment is the smallest thing that lets hosts and guests address each
other without routing, NAT, or a per-host overlay. It also matches the shape of
a small site: one gateway, one DHCP service, and one DNS service for everyone.
The cost is that every address must be unique across the segment, whether it
belongs to a host, a guest, or a service.

## Who owns which address

Address ownership is deliberately split:

- The router's DHCP service owns guest addresses. A guest asks for a lease when
  it boots.
- The repository owns static host addresses. A host must have an address before
  it can serve anything, and that address has to be stable across reboots.
- The repository also records the LAN's service addresses, such as the gateway,
  the NFS server, and reserved application addresses, because host and role
  configuration references them by name.

This split is why the site plan contains host addresses but no guest addresses.
Recording a guest address would duplicate the DHCP server's state and start to
rot as soon as a lease changed.

## Why guests use DHCP

A guest has no permanent place on the segment. It can be recreated, moved to
another host, or run beside a copy of itself. A MAC address is the stable
identity for that guest, and the DHCP server turns it into a lease. Pinning an
address is therefore a DHCP reservation keyed by MAC, not a repository edit.
The guest also receives its default route and DNS servers from the same lease,
so the guest definition stays independent of site-specific network details.

## Static hosts, dynamic guests

Static host addressing is a deliberate exception to the DHCP model. The host is
the anchor for remote administration and for the bridge itself; discovering its
address would make recovery harder when the network is the thing that broke.
The host address must sit outside the router's DHCP pool, otherwise the DHCP
server can hand the same address to another machine.

## What the plan does not own

The site plan is not a network inventory. It does not describe switch ports,
VLANs, firewall rules, or the router. It does not know which guest is currently
running or which lease it holds. It only holds the facts that source
configuration must agree on: the gateway, the host addresses, the bridge name,
and the names by which site services are referenced.
