{
  guest,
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

  # Address, default route, and DNS come from the LAN DHCP lease.
  networking.useDHCP = true;
}
