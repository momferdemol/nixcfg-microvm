{
  lib,
  ...
}:

{
  imports = [
    ../../modules/host
    ./hardware-configuration.nix
  ];

  # Trust operator only on tuf so workstation closures can be copied into the
  # host store for Harmonia to serve. Other hosts retain the default root-only
  # trusted users.
  nix.settings.trusted-users = lib.mkForce [
    "root"
    "operator"
  ];

  # Initial version, do not update
  system.stateVersion = "26.05";
}
