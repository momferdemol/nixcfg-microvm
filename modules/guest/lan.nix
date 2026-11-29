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

  networking.hostName = guest.name;
  networking.useDHCP = false;
  networking.interfaces.eth0.ipv4.addresses = [
    {
      address = guest.address;
      prefixLength = site.prefixLength;
    }
  ];
  networking.defaultGateway = {
    address = site.gateway;
    interface = "eth0";
  };
  networking.nameservers = [ site.gateway ];
}
