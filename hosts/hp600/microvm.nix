{ ... }:

{
  # networkd owns the wired interface; NetworkManager is disabled in
  # configuration.nix so the two stacks never manage eno1 at the same time.
  networking.useNetworkd = true;

  systemd.network = {
    enable = true;

    networks."10-eno1" = {
      matchConfig.Name = "eno1";
      address = [ "192.168.10.11/24" ];
      gateway = [ "192.168.10.1" ];
      dns = [ "192.168.10.1" ];
      networkConfig.DHCP = "no";
    };
  };

  microvm.vms.test = {
    config = import ../../guests/test.nix;
  };
}
