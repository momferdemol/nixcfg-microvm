{
  lib,
  site,
  nodeName,
  ...
}:

let
  devRecords = lib.mapAttrsToList (
    name: service: ''"${name}.${site.dev.domain}. A ${service.address}"''
  ) site.dev.services;
in
{
  imports = [
    ../../roles/dns.nix
  ];

  roles.dns = {
    enable = true;
    interfaces = [
      "127.0.0.1"
      site.hosts.${nodeName}.address
    ];
    allowedClients = [
      "127.0.0.0/8"
      site.lan
    ];
    privateDomains = [
      site.app.domain
      site.dev.domain
    ];
    # app.d35c.net redirects to the edge VIP; dev.d35c.net is a static zone
    # with explicit per-guest A records so each dev name resolves directly to
    # its guest without a wildcard.
    localZones = [
      "${site.app.domain}. redirect"
      "${site.dev.domain}. static"
    ];
    localData = [
      ''"${site.app.domain}. A ${site.app.address}"''
    ]
    ++ devRecords;
    useAsSystemResolver = false;
  };
}
