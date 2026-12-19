{
  agenix,
  config,
  lib,
  nodeName,
  pkgs,
  site,
  ...
}:

let
  wildcard = "*.${site.app.domain}";

  caddy = pkgs.caddy.withPlugins {
    plugins = [ "github.com/caddy-dns/route53@v1.6.3" ];
    hash = "sha256-3Y62ef07f3MjLjtdYSZqWCMNyPmOYeEW9tb9+PfrjVQ=";
  };

  ownProxy = site.app.proxies.${nodeName};
  peerName = lib.head (lib.remove nodeName (builtins.attrNames site.app.proxies));
  peerProxy = site.app.proxies.${peerName};

  # Upstream names double as subdomain labels. Prefix and normalize the
  # matcher identifier so it cannot collide with a Caddyfile keyword.
  matcher = name: "upstream_${lib.replaceStrings [ "-" ] [ "_" ] name}";

  upstreamRoutes = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (
      name: upstream: ''
        @${matcher name} host ${name}.${site.app.domain}
        handle @${matcher name} {
          reverse_proxy ${upstream}
        }
      ''
    ) site.app.upstreams
  );
in
{
  imports = [
    ../../modules/guest
    agenix.nixosModules.default
  ];

  microvm = {
    hypervisor = "qemu";
    vcpu = 1;
    mem = 512;
    volumes = [
      {
        mountPoint = "/var";
        image = "var.img";
        size = 4096; # MiB (4 GiB)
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

  services.caddy = {
    enable = true;
    package = caddy;
    environmentFile = config.age.secrets."route53.env".path;
    openFirewall = true;
    virtualHosts.${wildcard} = {
      hostName = wildcard;
      extraConfig = ''
        tls {
          dns route53
        }

        ${upstreamRoutes}
        handle {
          respond "Not found" 404
        }
      '';
    };
    extraConfig = ''
      http://${wildcard} {
        redir https://{host}{uri} 308
      }
    '';
  };

  services.keepalived = {
    enable = true;
    openFirewall = true;
    vrrpScripts.caddy-health = {
      script = "${lib.getExe' config.systemd.package "systemctl"} is-active --quiet caddy";
      user = "root";
      interval = 2;
      fall = 3;
      rise = 5;
      weight = -60;
    };
    vrrpInstances.app = {
      interface = "eth0";
      state = "BACKUP";
      virtualRouterId = 51;
      priority = ownProxy.priority;
      unicastSrcIp = ownProxy.address;
      unicastPeers = [ peerProxy.address ];
      virtualIps = [
        {
          addr = "${site.app.address}/${toString site.prefixLength}";
          dev = "eth0";
        }
      ];
      trackScripts = [ "caddy-health" ];
    };
  };

  system.stateVersion = "26.11";
}
