{ site, ... }:

{
  imports = [ ../../modules/guest ];

  microvm = {
    hypervisor = "qemu";
    vcpu = 2;
    mem = 3072;
    volumes = [
      {
        mountPoint = "/var";
        image = "var.img";
        size = 16384; # MiB (16 GiB)
      }
    ];
  };

  # Meilisearch and the headless browser stay at the module defaults (enabled).
  services.karakeep = {
    enable = true;
    extraEnvironment = {
      NEXTAUTH_URL = "https://karakeep.${site.app.domain}";
      DISABLE_NEW_RELEASE_CHECK = "true";
    };
  };

  # The baseline already opens TCP 22; add only the Karakeep HTTP port.
  networking.firewall.allowedTCPPorts = [ 3000 ];

  system.stateVersion = "26.11";
}
