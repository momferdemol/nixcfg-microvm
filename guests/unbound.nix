{ config, lib, pkgs, ... }:

{
  microvm = {
    hypervisor = "qemu";
    vcpu = 2;
    # 2048 hangs at exactly 2 GB on the microvm machine type.
    mem = 1024;

    # The guest is a LAN peer: qemu attaches to the tap created by the
    # runner's tap-up script, which the host also attaches to br0.
    interfaces = [
      {
        type = "tap";
        id = "vm-unbound";
        mac = "02:00:00:00:00:01";
      }
    ];

    # Persistent state only; the root filesystem stays disposable.
    volumes = [
      {
        mountPoint = "/var";
        image = "var.img";
        size = 512;
      }
    ];
  };

  # The runner's generated tap-up creates vm-unbound; attach it to the host
  # bridge so the guest is a port on the LAN segment.
  microvm.binScripts.tap-up = lib.mkAfter ''
    ${pkgs.iproute2}/bin/ip link set dev vm-unbound master br0
  '';

  networking.hostName = "unbound";
  networking.useDHCP = false;
  networking.interfaces.eth0.ipv4.addresses = [
    {
      address = "192.168.10.12";
      prefixLength = 24;
    }
  ];
  networking.defaultGateway = {
    address = "192.168.10.1";
    interface = "eth0";
  };
  networking.nameservers = [ "192.168.10.1" ];
  networking.firewall.allowedTCPPorts = [
    22
    53
  ];
  networking.firewall.allowedUDPPorts = [ 53 ];

  # Active fast fetch at login
  programs.bash = {
    loginShellInit = ''
      ${pkgs.fastfetch}/bin/fastfetch
    '';
  };

  # List packages installed in system profile.
  # Use https://search.nixos.org/ to search for packages (and options).
  environment.systemPackages = with pkgs; [
    dig
    dnsutils
    fastfetch
  ];

  # Forwarding LAN resolver, mirroring the Proxmox unbound VM. Bind the
  # explicit addresses so it does not contend with the systemd-resolved stub.
  services.unbound = {
    enable = true;
    enableRootTrustAnchor = true;
    settings = {
      server = {
        interface = [
          "127.0.0.1"
          "192.168.10.12"
        ];
        access-control = [
          "127.0.0.0/8 allow"
          "192.168.10.0/24 allow"
        ];
        qname-minimisation = true;
        verbosity = 1;
        private-domain = "app.d35c.net";
        local-zone = [ "app.d35c.net. redirect" ];
        local-data = [ ''"app.d35c.net. A 192.168.10.23"'' ];
      };
      forward-zone = [
        {
          name = ".";
          forward-addr = [
            "1.1.1.1"
            "9.9.9.9"
            "208.67.222.222"
          ];
        }
      ];
    };
  };

  # Key-only SSH for root. The host key lives on the persistent /var volume so
  # the guest keeps its identity across restarts.
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "prohibit-password";
    };
    hostKeys = [
      {
        path = "/var/lib/ssh/ssh_host_ed25519_key";
        type = "ed25519";
      }
    ];
  };

  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICXr+cQbVrhNqcxKyQ/txFwoURM2v57p8FlLqIlfhHi0 momfer.mol@pm.me"
  ];

  # Serial console autologin so the first foreground boot is inspectable even
  # without working networking.
  services.getty.autologinUser = "root";

  system.stateVersion = "26.05";
}
