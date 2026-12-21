# DNS staging and cutover

The site runs a node-local resolver while the router's resolver remains the
default for hosts and LAN clients. This is a staging arrangement, not a final
topology. `dev.d35c.net` names are served only by the node resolvers on hp1 and
hp2, so LAN clients must use one of those resolvers (or query it directly) to
resolve them; `tuf` hosts no DNS role.

## Two resolvers at once

During staging there are two resolvers on the segment: the router at the
gateway address and the node resolver at a host address. Clients keep using the
router, so an outage or misconfiguration in the node resolver cannot take the
LAN offline. The node resolver can still be queried directly by address, which
makes it testable before anyone depends on it.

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

## Why it is not the system resolver yet

`useAsSystemResolver` defaults to false. The nixpkgs unbound module would
otherwise prepend `127.0.0.1` to the host's nameserver list, silently changing
the host's resolver as a side effect of enabling the role. Keeping the option
false preserves the host's existing resolver and makes the cutover an explicit
decision rather than an accident of enabling a service.

The resolver also starts after `network-online.target`, because it binds the
bridge address. Starting earlier would race the bridge and leave the service
unable to listen.

## What cutover changes conceptually

A real cutover moves clients from the gateway resolver to the node resolver and
decides whether the host uses the local resolver. It is a separate change
because it changes failure behaviour for every client and because it must
account for redundancy: a single node resolver is a single point of failure,
while several independent resolvers must agree on local zones. The staged
configuration deliberately leaves those choices open.
