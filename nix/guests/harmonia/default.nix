{
  agenix,
  config,
  pkgs,
  site,
  ...
}:

let
  service = site.dev.services.harmonia;
  domain = "harmonia.${site.dev.domain}";
  caddy = import ../../lib/caddy-route53.nix { inherit pkgs; };
in
{
  imports = [
    ../../modules/guest
    agenix.nixosModules.default
  ];

  microvm = {
    hypervisor = "qemu";
    vcpu = 2;
    mem = 1024;
    volumes = [
      {
        mountPoint = "/var";
        image = "var.img";
        size = 4096; # MiB (4 GiB)
      }
    ];
    # Share tuf's host Nix store and metadata database read-only. A /nix/store
    # share automatically sets storeOnDisk = false, so no guest-local store
    # disk is built.
    shares = [
      {
        tag = "host-nix-store";
        source = "/nix/store";
        mountPoint = "/nix/store";
        proto = "virtiofs";
        readOnly = true;
      }
      {
        tag = "host-nix-db";
        source = "/nix/var/nix/db";
        mountPoint = "/run/host-nix-db";
        proto = "virtiofs";
        readOnly = true;
      }
    ];
  };

  age = {
    identityPaths = [ "/var/lib/ssh/ssh_host_ed25519_key" ];
    secrets."route53.env" = {
      file = ../../secrets/route53.env.age;
      mode = "0400";
      owner = "root";
    };
    secrets."harmonia-signing-key" = {
      file = ../../secrets/harmonia-signing-key.age;
      mode = "0400";
      owner = "root";
    };
  };

  services.harmonia.cache = {
    enable = true;
    settings = {
      bind = "127.0.0.1:${toString service.port}";
      nix_db_path = "/run/host-nix-db/db.sqlite";
    };
    signKeyPaths = [ config.age.secrets."harmonia-signing-key".path ];
  };

  services.caddy = {
    enable = true;
    package = caddy;
    environmentFile = config.age.secrets."route53.env".path;
    virtualHosts.${domain} = {
      hostName = domain;
      extraConfig = ''
        tls {
          dns route53
          # Route53 changes can take a few seconds to reach all authoritative
          # nameservers; wait before querying public resolvers for the TXT.
          propagation_delay 15s
          resolvers 1.1.1.1 8.8.8.8
        }

        reverse_proxy 127.0.0.1:${toString service.port}
      '';
    };
    extraConfig = ''
      http://${domain} {
        redir https://{host}{uri} 308
      }
    '';
  };

  # Caddy terminates HTTP/HTTPS on the guest; Harmonia stays on loopback.
  # The extra virtiofs PCI devices otherwise shift the predictable interface
  # name away from eth0, so keep the kernel name the baseline module configures.
  networking = {
    usePredictableInterfaceNames = false;
    firewall.allowedTCPPorts = [ 80 443 ];
  };

  system.stateVersion = "26.11";
}
