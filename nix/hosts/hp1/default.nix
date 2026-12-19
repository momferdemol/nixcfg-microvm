{
  ...
}:

{
  imports = [
    ../../modules/host
    ../../modules/host/app-dns.nix
    ./hardware-configuration.nix
  ];

  # Initial version, do not update
  system.stateVersion = "26.05";
}
