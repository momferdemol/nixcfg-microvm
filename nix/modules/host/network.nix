{
  config,
  lib,
  nodeName,
  site,
  ...
}:

let
  node = site.hosts.${nodeName};

  # A DNS host prefers its own local unbound, then falls back to the other
  # sites in the list. Other hosts use the full list in order. Both
  # networking.nameservers and the bridge DNS derive from this one list so they
  # cannot drift.
  resolvers =
    if builtins.elem node.address site.resolvers then
      [ "127.0.0.1" ] ++ lib.filter (address: address != node.address) site.resolvers
    else
      site.resolvers;
in
{
  # networkd owns the wired interface; NetworkManager is disabled in base.nix
  # so the two stacks never manage the uplink at the same time.
  networking.useNetworkd = true;

  networking.nameservers = resolvers;

  systemd.network = {
    enable = true;

    # The bridge carries the host's LAN address so the wired port and guest
    # taps share one L2 segment.
    netdevs."10-${site.bridge}" = {
      netdevConfig = {
        Name = site.bridge;
        Kind = "bridge";
      };
    };

    networks."10-${site.bridge}" = {
      matchConfig.Name = site.bridge;
      address = [ "${node.address}/${toString site.prefixLength}" ];
      gateway = [ site.gateway ];
      dns = resolvers;
      networkConfig.DHCP = "no";
    };

    # The uplink is only a bridge port; it must not hold an address of its own.
    networks."10-${node.uplink}" = {
      matchConfig.Name = node.uplink;
      networkConfig = {
        Bridge = site.bridge;
        DHCP = "no";
      };
    };
  };
}
