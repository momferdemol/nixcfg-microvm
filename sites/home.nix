{
  # Shared LAN facts for every node and guest in this site. Host addresses
  # must be unique because both nodes share one L2 segment. Guests obtain their
  # address from the LAN DHCP service; a guest entry pins only its MAC and tap.
  lan = "192.168.10.0/24";
  prefixLength = 24;
  gateway = "192.168.10.1";
  bridge = "br0";
  app = "192.168.10.12";
  dev = "192.168.10.17";

  # LAN NFS server and the exports it publishes. A consumer references an
  # export by name so the server and path live in one place.
  nas = "192.168.10.14";
  shares = {
    video = "/mnt/media/video";
  };

  hosts = {
    hp1 = {
      address = "192.168.10.11";
      uplink = "eno1";
      guests = {
        jellyfin = {
          mac = "02:00:00:00:11:01";
        };
      };
    };

    hp2 = {
      address = "192.168.10.16";
      uplink = "eno1";
      guests = { };
    };
  };
}
