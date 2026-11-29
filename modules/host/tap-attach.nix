{
  lib,
  pkgs,
  site,
  tap,
  ...
}:

{
  # This module is injected into the guest evaluation by the host. The guest
  # declares its tap; the host owns the bridge attachment.
  microvm.binScripts.tap-up = lib.mkAfter ''
    ${pkgs.iproute2}/bin/ip link set dev ${tap} master ${site.bridge}
  '';
}
