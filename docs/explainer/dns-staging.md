# DNS staging and cutover

The site runs node-local resolvers on hp1 and hp2 while the router's resolver
remains the default for LAN clients. Hosts now use the explicit site resolver
list from `site.resolvers`: hp1 resolves through `127.0.0.1` then `192.168.10.12`,
hp2 through `127.0.0.1` then `192.168.10.11`, and `tuf` through
`192.168.10.11` then `192.168.10.12`. `dev.d35c.net` names are served only by
the node resolvers on hp1 and hp2, including `forgejo.dev.d35c.net A
192.168.10.25` and `harmonia.dev.d35c.net A 192.168.10.26`. LAN clients must
still use one of those resolvers (or query it directly) to resolve them; `tuf`
hosts no DNS role.

## Two resolvers at once

During staging there are two kinds of resolver on the segment: the router at
the gateway address and the node resolvers at the host addresses. Hosts use the
explicit site resolver list with local-first peer fallback, while LAN clients
keep using the router, so an outage or misconfiguration in the node resolvers
does not take those remaining clients offline. The node resolvers can still be
queried directly by address, which makes them testable before the router's
scope is cut over.

The alternative, switching every client at once, couples the resolver rollout
to a network-wide outage risk. Staging accepts a period of duplicated DNS work
in exchange for a reversible introduction.

## Why the role forwards instead of recursing

The role forwards the root zone to a small set of upstream resolvers. A
forwarding resolver is easier to reason about at a small site: upstream
behaviour is explicit, the firewall only needs to reach known addresses, and
there is no need to operate a full recursive resolver. The tradeoff is a
dependency on those upstreams and a smaller cache than a busy recursive
resolver would build.

## DNSSEC and local names

DNSSEC validation uses a root trust anchor. Public names with broken signatures
fail instead of returning an unvalidated answer. Local names are the exception:
a site-local zone is marked private and answered from local data, because no
public chain can sign it. The local zone therefore behaves differently from a
forwarded name, and that difference is intentional.

Local answers do not need an uplink. Forwarded answers do. This is why the
resolver can be useful for site names even while the WAN is down, and why
public-name tests fail when the bridge has no working uplink.

## Why unbound is not the implicit system resolver

`useAsSystemResolver` remains false. The nixpkgs unbound module would otherwise
prepend `127.0.0.1` to the host's nameserver list, silently changing the host's
resolver as a side effect of enabling the role. Keeping the option false leaves
resolver selection to the explicit `site.resolvers` list in
`nix/modules/host/network.nix`, including the `127.0.0.1` local entry and peer
fallback order for hp1 and hp2. Unbound still listens on loopback and forwards
public queries directly to its configured public forwarders, so there is no
recursive dependency between the hosts.

The resolver also starts after `network-online.target`, because it binds the
bridge address. Starting earlier would race the bridge and leave the service
unable to listen.

## What cutover changes conceptually

A real cutover moves LAN clients from the gateway resolver to the node
resolvers. Hosts already use the explicit local-first list, while clients are a
separate decision because moving them changes failure behaviour for every
client and requires the independent resolvers to agree on local zones. The
staged configuration keeps LAN client resolver configuration open.
