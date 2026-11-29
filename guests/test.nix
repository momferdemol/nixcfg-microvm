{ config, lib, pkgs, ... }:

{
  microvm = {
    hypervisor = "qemu";
    vcpu = 2;
    # 2048 hangs at exactly 2 GB on the microvm machine type.
    mem = 1024;

    # qemu user-mode networking: the guest gets a slirp DHCP lease and is only
    # reachable through the host-side forward below.
    interfaces = [
      {
        type = "user";
        id = "usernet";
        mac = "02:00:00:00:00:01";
      }
    ];

    forwardPorts = [
      {
        from = "host";
        host.address = "127.0.0.1";
        host.port = 2222;
        guest.port = 22;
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

  networking.hostName = "test";
  networking.useDHCP = true;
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
