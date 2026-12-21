{
  agenix,
  config,
  pkgs,
  site,
  ...
}:

let
  service = site.dev.services.forgejo;
  domain = "forgejo.${site.dev.domain}";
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
    mem = 3072;
    volumes = [
      {
        mountPoint = "/var";
        image = "var.img";
        size = 32768; # MiB (32 GiB)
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
  };

  services.forgejo = {
    enable = true;
    # The NixOS module defaults to forgejo-lts; pin the rolling package.
    package = pkgs.forgejo;
    database.type = "sqlite3";
    settings = {
      server = {
        HTTP_ADDR = "127.0.0.1";
        HTTP_PORT = service.port;
        DOMAIN = domain;
        ROOT_URL = "https://${domain}/";
        SSH_DOMAIN = domain;
        SSH_PORT = 22;
      };
      session.COOKIE_SECURE = true;
      service.DISABLE_REGISTRATION = true;
    };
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

  # Caddy terminates HTTP/HTTPS on the guest; Forgejo stays on loopback.
  networking.firewall.allowedTCPPorts = [ 80 443 ];

  system.stateVersion = "26.11";
}
