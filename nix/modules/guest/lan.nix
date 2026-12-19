{
  guest,
  site,
  tap,
  ...
}:

{
  # The guest only knows its tap. The host attaches that tap to the site
  # bridge through the injected tap-attach module.
  microvm.interfaces = [
    {
      type = "tap";
      id = tap;
      mac = guest.mac;
    }
  ];

  networking = {
    hostName = guest.name;
    useNetworkd = true;
  } // (
    if guest ? address then
      {
        # A fixed guest address uses the site's prefix, gateway, and DNS.
        useDHCP = false;
        defaultGateway = {
          address = site.gateway;
          interface = "eth0";
        };
        nameservers = [ site.gateway ];
        interfaces.eth0 = {
          useDHCP = false;
          ipv4.addresses = [
            {
              address = guest.address;
              prefixLength = site.prefixLength;
            }
          ];
        };
      }
    else
      {
        # Address, default route, and DNS come from the LAN DHCP lease.
        useDHCP = true;
      }
  );
}
