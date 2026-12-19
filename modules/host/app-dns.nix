{
  site,
  nodeName,
  ...
}:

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
    privateDomains = [ site.app.domain ];
    localZones = [ "${site.app.domain}. redirect" ];
    localData = [ ''"${site.app.domain}. A ${site.app.address}"'' ];
    useAsSystemResolver = false;
  };
}
