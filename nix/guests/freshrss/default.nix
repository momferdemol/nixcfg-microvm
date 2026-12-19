{
  agenix,
  config,
  site,
  ...
}:

{
  imports = [
    ../../modules/guest
    agenix.nixosModules.default
  ];

  microvm = {
    hypervisor = "qemu";
    vcpu = 1;
    mem = 1024;
    volumes = [
      {
        mountPoint = "/var";
        image = "var.img";
        size = 8192; # MiB (8 GiB)
      }
    ];
  };

  age = {
    identityPaths = [ "/var/lib/ssh/ssh_host_ed25519_key" ];
    secrets."freshrss-password" = {
      file = ../../secrets/freshrss-password.age;
      mode = "0400";
      owner = "freshrss";
    };
  };

  services.freshrss = {
    enable = true;
    defaultUser = "freshrss";
    authType = "form";
    passwordFile = config.age.secrets."freshrss-password".path;
    baseUrl = "https://freshrss.${site.app.domain}";
    database.type = "sqlite";
    api.enable = false;
  };

  # The FreshRSS module lets nginx fall back to port 80. Bind only to TCP
  # 5000 and leave port 80 free for a later service.
  services.nginx.virtualHosts.${config.services.freshrss.virtualHost}.listen = [
    {
      addr = "0.0.0.0";
      port = 5000;
      ssl = false;
    }
  ];

  networking.firewall.allowedTCPPorts = [ 5000 ];

  system.stateVersion = "26.11";
}
