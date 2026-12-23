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

- The router's DHCP service owns dynamic guest addresses. A guest asks for a
  lease when it boots, unless its site entry declares a fixed `address`.
- The repository owns static host addresses and any fixed guest addresses
  declared in guest entries. Those addresses must sit outside the DHCP scope
  so the router does not hand them to another device.
- The repository also records the LAN's service addresses, such as the gateway,
  the NFS server, and reserved application addresses, because host and role
  configuration references them by name.

This split is why the site plan contains host addresses but no guest addresses
in guest entries by default. Recording a lease address there would duplicate
the DHCP server's state and start to rot as soon as a lease changed. A guest
entry opts into a fixed address only when the address must be outside the DHCP
scope.

## Named service endpoints

The site plan uses fixed guest addressing for named service endpoints. The
`site.app` edge definition owns the `app.d35c.net` domain, the VIP
`192.168.10.16`, the proxy guests' fixed management addresses
(`192.168.10.18` and `192.168.10.19`), and named upstreams
`karakeep = "192.168.10.22:3000"`, `jellyfin = "192.168.10.23:8096"`, and
`freshrss = "192.168.10.24:5000"`. The proxy guest entries take their fixed
addresses from `site.app.proxies`; the Karakeep, Jellyfin, and FreshRSS guest
entries declare fixed addresses `.22`, `.23`, and `.24` that are also used to
build the matching upstream endpoints. `.18`, `.19`, `.22`, `.23`, and `.24`
are outside the router's DHCP pool and are not reservations.
The site plan records these shared values because edge DNS, VRRP, guest
networking, and route configuration must reference the same addresses without
drifting.

The `site.dev` definition owns the `dev.d35c.net` domain and a map of dev
services with fixed addresses and ports:
`forgejo = "192.168.10.25:3000"` and `harmonia = "192.168.10.26:5000"`. The
Forgejo and Harmonia guest entries on tuf take their addresses from
`site.dev.services`, and the same map drives the dev DNS records. The retired
placeholder `192.168.10.17` remains unused. `.25` and `.26` are outside the
router's DHCP pool and are not reservations.

The shared `site.app` and `site.dev` entries drive the dual-host DNS zones.
`nix/modules/host/app-dns.nix` configures unbound on both hp1 and hp2 so each
host listens on its own site address and answers:

- `app.d35c.net` and its subdomains with the edge VIP `.16` via a `redirect`
  zone;
- `dev.d35c.net` via a `static` zone with explicit per-service records that
  point directly at each dev guest, currently
  `forgejo.dev.d35c.net A 192.168.10.25` and
  `harmonia.dev.d35c.net A 192.168.10.26`. There is no wildcard under
  `dev.d35c.net` and no proxy hop.

Host resolver settings derive from the explicit `site.resolvers` list
(`192.168.10.11` and `192.168.10.12`): hp1 uses `127.0.0.1` then
`192.168.10.12`, hp2 uses `127.0.0.1` then `192.168.10.11`, and tuf uses both
hp addresses without running a DNS role. DNS therefore survives the loss of
either host while router and LAN client resolver settings remain external. LAN
clients must still use hp1 or hp2 as their resolver to see dev names; the
router resolver does not serve them until cutover. `tuf` hosts no DNS role and
serves no dev records itself.

## Why guests use DHCP by default

Most guests have no permanent place on the segment. A guest can be recreated,
moved to another host, or run beside a copy of itself. A MAC address is the
stable identity for that guest, and the DHCP server turns it into a lease.
Pinning a DHCP guest's address is therefore a DHCP reservation keyed by MAC, not
a repository edit. The guest also receives its default route and DNS servers
from the same lease, so the guest definition stays independent of site-specific
network details.

A guest that needs a stable address outside the DHCP scope, such as an edge
proxy management address or a named service endpoint, instead declares a fixed
`address` in its site entry. The guest then configures that address statically
with the site prefix, default route, and gateway DNS from the site plan.

## Static hosts and fixed guests

Static host addressing is a deliberate exception to the DHCP model. The host is
the anchor for remote administration and for the bridge itself; discovering its
address would make recovery harder when the network is the thing that broke.
The host address must sit outside the router's DHCP pool, otherwise the DHCP
server can hand the same address to another machine. The same rule applies to
fixed guest addresses declared in the site plan: they must be outside the DHCP
scope and not already used on the segment.

## What the plan does not own

The site plan is not a network inventory. It does not describe switch ports,
VLANs, firewall rules, or the router. It does not know which guest is currently
running or which lease it holds. It only holds the facts that source
configuration must agree on: the gateway, the host addresses, the bridge name,
the app edge definition, the dev service map, and the names by which site
services are referenced.
