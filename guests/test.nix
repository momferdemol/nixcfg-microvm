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
        id = "vm-test";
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

  # The runner's generated tap-up creates vm-test; attach it to the host
  # bridge so the guest is a port on the LAN segment.
  microvm.binScripts.tap-up = lib.mkAfter ''
    ${pkgs.iproute2}/bin/ip link set dev vm-test master br0
  '';

  networking.hostName = "test";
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
  networking.firewall.allowedTCPPorts = [ 22 ];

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
