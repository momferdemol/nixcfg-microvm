# Bridged host networking

## What it provides

`nix/modules/host/network.nix` puts the node on the LAN through a systemd-networkd
bridge.

- The bridge named by the site plan carries the node's static address, gateway,
  and DNS server.
- The uplink interface is a bridge member with no address of its own and DHCP
  disabled.
- The host resolver is set to the site gateway during the staged DNS cutover.
- NetworkManager stays disabled so only one stack manages the uplink.

## Behaviour

Host and guest taps share the bridge, so they sit on the same L2 segment as the
physical LAN. The host address moves from the uplink to the bridge; if the
bridge fails to come up, the node is unreachable over the network and must be
recovered from the console or a previous generation. The bridge must exist
before a guest tap is attached, which is why the tap unit waits for
`network-online.target`.

## Scope

Addressing is static for hosts, DHCP by default for guests, and optionally
static for guests that declare a fixed address. The module does not configure
the router, the DHCP service, or DNS; it only places the host on the shared
segment.
