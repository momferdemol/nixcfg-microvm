{
  config,
  lib,
  nodeName,
  site,
  ...
}:

let
  node = site.hosts.${nodeName};
in
{
  # networkd owns the wired interface; NetworkManager is disabled in base.nix
  # so the two stacks never manage the uplink at the same time.
  networking.useNetworkd = true;

  # Keep the host on the site gateway resolver during the staged cutover.
  networking.nameservers = [ site.gateway ];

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
      dns = [ site.gateway ];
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
