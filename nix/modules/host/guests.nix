{
  agenix,
  lib,
  nodeName,
  site,
  ...
}:

let
  guests = site.hosts.${nodeName}.guests;

  mkGuest =
    name: guestEntry:
    let
      tap = guestEntry.tap or "vm-${name}";
    in
    {
      specialArgs = {
        inherit agenix nodeName site tap;
        guest = guestEntry // { inherit name; };
      };
      extraModules = [ ./tap-attach.nix ];
      config = import ../../guests/${name}/default.nix;
    };
in
{
  microvm.vms = lib.mapAttrs mkGuest guests;

  # Extend the microvm template unit for each instance instead of generating
  # a standalone unit that would drop its ExecStart. The bridge must exist
  # before the tap is attached.
  systemd.services = lib.mapAttrs' (
    name: _:
    lib.nameValuePair "microvm-tap-interfaces@${name}" {
      overrideStrategy = "asDropin";
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
    }
  ) guests;
}
