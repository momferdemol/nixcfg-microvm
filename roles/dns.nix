{
  config,
  lib,
  ...
}:

let
  cfg = config.roles.dns;
in
{
  options.roles.dns = {
    enable = lib.mkEnableOption "LAN DNS role";

    interfaces = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "127.0.0.1" ];
      description = "Addresses the resolver listens on.";
    };

    allowedClients = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "127.0.0.0/8" ];
      description = "Networks allowed to query the resolver.";
    };

    forwarders = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "1.1.1.1"
        "9.9.9.9"
        "208.67.222.222"
      ];
      description = "Upstream resolvers for the root forward zone.";
    };

    privateDomains = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Domains treated as private (no DNSSEC validation).";
    };

    localZones = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Local zone declarations in unbound syntax.";
    };

    localData = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Local records in unbound syntax.";
    };

    useAsSystemResolver = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether unbound should become the host's system resolver. Keeping this
        false avoids prepending 127.0.0.1 to networking.nameservers during the
        staged cutover.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.unbound = {
      enable = true;
      enableRootTrustAnchor = true;
      resolveLocalQueries = cfg.useAsSystemResolver;
      settings = {
        server = {
          interface = cfg.interfaces;
          access-control = map (client: "${client} allow") cfg.allowedClients;
          qname-minimisation = true;
          verbosity = 1;
        }
        // lib.optionalAttrs (cfg.privateDomains != [ ]) {
          private-domain = cfg.privateDomains;
        }
        // lib.optionalAttrs (cfg.localZones != [ ]) {
          local-zone = cfg.localZones;
        }
        // lib.optionalAttrs (cfg.localData != [ ]) {
          local-data = cfg.localData;
        };

        forward-zone = [
          {
            name = ".";
            forward-addr = cfg.forwarders;
          }
        ];
      };
    };

    networking.firewall.allowedTCPPorts = [ 53 ];
    networking.firewall.allowedUDPPorts = [ 53 ];

    # The bridge address must exist before unbound binds it.
    systemd.services.unbound = {
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
    };
  };
}
