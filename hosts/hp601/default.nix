{
  imports = [
    ../../modules/host
    ./hardware-configuration.nix
  ];

  # roles.dns is intentionally disabled on hp601 for now. To serve DNS from
  # this node later, import ../../roles/dns.nix and enable roles.dns with
  # interfaces = [ "127.0.0.1" site.hosts.${nodeName}.address ].

  # Initial version, do not update
  system.stateVersion = "26.05";
}
