{
  # Shared LAN facts for every node and guest in this site. Host and guest
  # addresses must be unique because both nodes share one L2 segment.
  lan = "192.168.10.0/24";
  prefixLength = 24;
  gateway = "192.168.10.1";
  bridge = "br0";
  app = "192.168.10.23";

  hosts = {
    hp600 = {
      address = "192.168.10.11";
      uplink = "eno1";
      guests = { };
    };

    hp601 = {
      address = "192.168.10.13";
      uplink = "eno1";
      guests = { };
    };
  };
}
