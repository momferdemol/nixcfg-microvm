{
  lib,
  site,
}:

let
  hosts = site.hosts or { };
  bridge = site.bridge or null;

  guests = lib.concatLists (
    lib.mapAttrsToList (
      node: host:
      lib.mapAttrsToList (
        name: entry:
        let
          mac = entry.mac or null;
          tap = entry.tap or "vm-${name}";
          macIsString = builtins.isString mac;
          tapIsString = builtins.isString tap;
        in
        {
          inherit
            node
            name
            host
            mac
            tap
            macIsString
            tapIsString
            ;
          macIsValid = macIsString && builtins.match "^[0-9a-fA-F]{2}(:[0-9a-fA-F]{2}){5}$" mac != null;
          tapLength = if tapIsString then builtins.stringLength tap else 0;
          tapHasValidChars =
            tapIsString && builtins.match "^[A-Za-z0-9_.-]+$" tap != null && tap != "." && tap != "..";
          nameIsValid = builtins.match "^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$" name != null;
        }
      ) (host.guests or { })
    ) hosts
  );

  macErrors = lib.concatMap (
    guest:
    if guest.mac == null then
      [ "${guest.node}/${guest.name}: missing MAC" ]
    else if !guest.macIsString || !guest.macIsValid then
      [ "${guest.node}/${guest.name}: MAC \"${toString guest.mac}\" is not six colon-separated hexadecimal octets" ]
    else
      [ ]
  ) guests;

  macGroups = lib.groupBy (guest: lib.toLower guest.mac) (
    lib.filter (guest: guest.macIsString && guest.macIsValid) guests
  );

  duplicateMacErrors = lib.concatMap (
    group:
    if lib.length group > 1 then
      [
        "${(lib.head group).mac}: duplicate MAC for ${
          lib.concatMapStringsSep ", " (guest: "${guest.node}/${guest.name}") group
        }"
      ]
    else
      [ ]
  ) (lib.attrValues macGroups);

  tapTypeErrors = lib.concatMap (
    guest:
    if !guest.tapIsString then
      [ "${guest.node}/${guest.name}: tap must be a string" ]
    else
      [ ]
  ) guests;

  tapLengthErrors = lib.concatMap (
    guest:
    if guest.tapIsString && (guest.tapLength < 1 || guest.tapLength > 15) then
      [ "${guest.node}/${guest.name}: tap \"${guest.tap}\" is ${toString guest.tapLength} characters (maximum 15)" ]
    else
      [ ]
  ) guests;

  tapCharacterErrors = lib.concatMap (
    guest:
    if guest.tapIsString && !guest.tapHasValidChars then
      [ "${guest.node}/${guest.name}: tap \"${guest.tap}\" must contain only letters, digits, _, -, or ." ]
    else
      [ ]
  ) guests;

  tapGroups = lib.groupBy (guest: "${guest.node}/${guest.tap}") (
    lib.filter (guest: guest.tapIsString) guests
  );

  duplicateTapErrors = lib.concatMap (
    group:
    if lib.length group > 1 then
      [
        "${(lib.head group).node}: duplicate tap \"${(lib.head group).tap}\" for ${
          lib.concatMapStringsSep ", " (guest: guest.name) group
        }"
      ]
    else
      [ ]
  ) (lib.attrValues tapGroups);

  tapCollisionErrors = lib.concatMap (
    guest:
    if !guest.tapIsString then
      [ ]
    else if guest.tap == bridge then
      [ "${guest.node}/${guest.name}: tap \"${guest.tap}\" collides with the site bridge" ]
    else if guest.tap == (guest.host.uplink or null) then
      [ "${guest.node}/${guest.name}: tap \"${guest.tap}\" collides with the host uplink" ]
    else
      [ ]
  ) guests;

  nameErrors = lib.concatMap (
    guest:
    if guest.nameIsValid then
      [ ]
    else
      [
        "${guest.node}/${guest.name}: guest name \"${guest.name}\" is not a valid DNS hostname label (1-63 lowercase letters, digits, or hyphens, starting and ending alphanumeric)"
      ]
  ) guests;

  errors = lib.sort (a: b: a < b) (
    macErrors
    ++ duplicateMacErrors
    ++ tapTypeErrors
    ++ tapLengthErrors
    ++ tapCharacterErrors
    ++ duplicateTapErrors
    ++ tapCollisionErrors
    ++ nameErrors
  );
in
if errors == [ ] then
  site
else
  throw (
    "site validation failed:\n"
    + lib.concatMapStringsSep "\n" (error: "  - ${error}") errors
  )
