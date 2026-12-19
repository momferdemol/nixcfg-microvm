let
  app = {
    domain = "app.d35c.net";
    address = "192.168.10.16";
    proxies = {
      hp1 = {
        address = "192.168.10.18";
        priority = 150;
      };
      hp2 = {
        address = "192.168.10.19";
        priority = 100;
      };
    };
    upstreams = {
      jellyfin = "192.168.10.23:8096";
      freshrss = "192.168.10.24:5000";
    };
  };
in
{
  # Shared LAN facts for every node and guest in this site. Host addresses
  # must be unique because all hosts share one L2 segment. Guests default to
  # DHCP and pin their MAC and tap; an optional fixed `address` opts a guest
  # into static IPv4 configuration from the site prefix, gateway, and DNS.
  lan = "192.168.10.0/24";
  prefixLength = 24;
  gateway = "192.168.10.1";
  bridge = "br0";
  inherit app;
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
        proxy = {
          mac = "02:00:00:00:11:02";
          address = app.proxies.hp1.address;
        };
        freshrss = {
          mac = "02:00:00:00:11:03";
        };
      };
    };

    hp2 = {
      address = "192.168.10.12";
      uplink = "eno1";
      guests = {
        proxy = {
          mac = "02:00:00:00:12:02";
          address = app.proxies.hp2.address;
        };
      };
    };
    
    tuf = {
      address = "192.168.10.13";
      uplink = "enp4s0";
      guests = { };
    };
  };
}
