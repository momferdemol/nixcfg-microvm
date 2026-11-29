{ ... }:

{
  # networkd owns the wired interface; NetworkManager is disabled in
  # configuration.nix so the two stacks never manage eno1 at the same time.
  networking.useNetworkd = true;

  systemd.network = {
    enable = true;

    # br0 carries the host's LAN address so the wired port and the unbound
    # guest's tap can share one L2 segment.
    netdevs."10-br0" = {
      netdevConfig = {
        Name = "br0";
        Kind = "bridge";
      };
    };

    networks."10-br0" = {
      matchConfig.Name = "br0";
      address = [ "192.168.10.11/24" ];
      gateway = [ "192.168.10.1" ];
      dns = [ "192.168.10.1" ];
      networkConfig.DHCP = "no";
    };

    # eno1 is only a bridge port; it must not hold an address of its own.
    networks."10-eno1" = {
      matchConfig.Name = "eno1";
      networkConfig = {
        Bridge = "br0";
        DHCP = "no";
      };
    };
  };

  # br0 must be configured before the tap is attached. network.target alone
  # does not guarantee that systemd-networkd has created the bridge.
  systemd.services."microvm-tap-interfaces@unbound" = {
    # Extend the microvm template unit for this instance instead of
    # generating a standalone unit that would drop its ExecStart.
    overrideStrategy = "asDropin";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
  };

  microvm.vms.unbound = {
    config = import ../../guests/unbound.nix;
  };
}
