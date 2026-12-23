let
  adminKeys = import ../lib/keys.nix;

  hp1Proxy = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILxhog8XFNydeTI5eUAXO0RfLBFw7Y0ygb0MqSBJcj6N root@proxy";
  hp2Proxy = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILtzbtLLdg0KWjU7PZTuUsJ37nt2RanhZHSMoyHJN09o root@proxy";
  hp1FreshRss = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINg5ThGbWd20LyFE3SbEgpJ+MtQx4DpuL/l67NpTVhKZ root@freshrss";
  tufForgejo = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEOo1sZWldWTd0UsTh11pLIWaGIiXzqKcC1UpwMmMBGO root@forgejo";
  tufHarmonia = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOurUxPyIfE+aX2Qv4smYMFwbv/quLySP4tRvl/UJlTe root@harmonia";
in
{
  # Route53 DNS-01 credentials consumed by Caddy on both proxy guests, the
  # Forgejo guest on tuf, and the Harmonia guest on tuf.
  "route53.env.age".publicKeys = adminKeys ++ [
    hp1Proxy
    hp2Proxy
    tufForgejo
    tufHarmonia
  ];

  # Dedicated binary-cache signing key consumed by Harmonia on tuf.
  "harmonia-signing-key.age".publicKeys = adminKeys ++ [
    tufHarmonia
  ];

  # FreshRSS default-user password consumed by the FreshRSS config service.
  "freshrss-password.age".publicKeys = adminKeys ++ [
    hp1FreshRss
  ];
}
