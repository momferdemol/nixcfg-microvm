let
  # Allocated fixed addresses for named service guests. The matching edge
  # upstream endpoints are built from the same values so guest networking and
  # edge routing cannot drift apart.
  serviceAddresses = {
    karakeep = "192.168.10.22";
    jellyfin = "192.168.10.23";
    freshrss = "192.168.10.24";
  };

  # Dev services on tuf are reached directly at their fixed guest addresses.
  # The domain, service ports, guest addressing, and local DNS records all
  # derive from this map so they cannot drift apart.
  dev = {
    domain = "dev.d35c.net";
    services = {
      forgejo = {
        address = "192.168.10.25";
        port = 3000;
      };
      harmonia = {
        address = "192.168.10.26";
        port = 5000;
      };
    };
  };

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
      karakeep = "${serviceAddresses.karakeep}:3000";
      jellyfin = "${serviceAddresses.jellyfin}:8096";
      freshrss = "${serviceAddresses.freshrss}:5000";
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
  # Explicit host resolver addresses for the site's two DNS hosts, in preference
  # order. Hosts whose own address appears here prefer their local unbound first.
  resolvers = [
    "192.168.10.11"
    "192.168.10.12"
  ];
  inherit app dev;

  # Public trust material for the private Harmonia binary cache. The signing
  # key itself is stored only as agenix ciphertext under nix/secrets/.
  cache = {
    url = "https://harmonia.dev.d35c.net";
    publicKey = "harmonia.dev.d35c.net-1:CaPXbneCMirFYcHYHrscK9Xdwkwf+vd1BYkijP/WoD8=";
  };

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
        proxy = {
          mac = "02:00:00:00:11:02";
          address = app.proxies.hp1.address;
        };
        jellyfin = {
          mac = "02:00:00:00:11:01";
          address = serviceAddresses.jellyfin;
        };
        freshrss = {
          mac = "02:00:00:00:11:03";
          address = serviceAddresses.freshrss;
        };
        karakeep = {
          mac = "02:00:00:00:11:04";
          address = serviceAddresses.karakeep;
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
      guests = {
        forgejo = {
          mac = "02:00:00:00:13:01";
          address = dev.services.forgejo.address;
        };
        harmonia = {
          mac = "02:00:00:00:13:02";
          address = dev.services.harmonia.address;
        };
      };
    };
  };
}
