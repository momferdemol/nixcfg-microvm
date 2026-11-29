{
  site,
  nodeName,
  ...
}:

{
  imports = [
    ../../modules/host
    ../../roles/dns.nix
    ./hardware-configuration.nix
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
    privateDomains = [ "app.d35c.net" ];
    localZones = [ "app.d35c.net. redirect" ];
    localData = [ ''"app.d35c.net. A ${site.app}"'' ];
    useAsSystemResolver = false;
  };

  # Initial version, do not update
  system.stateVersion = "26.05";
}
