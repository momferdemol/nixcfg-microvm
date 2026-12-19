let
  adminKeys = import ../lib/keys.nix;

  hp1Proxy = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILxhog8XFNydeTI5eUAXO0RfLBFw7Y0ygb0MqSBJcj6N root@proxy";
  hp2Proxy = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILtzbtLLdg0KWjU7PZTuUsJ37nt2RanhZHSMoyHJN09o root@proxy";
in
{
  # Route53 DNS-01 credentials consumed by Caddy on both proxy guests.
  "route53.env.age".publicKeys = adminKeys ++ [
    hp1Proxy
    hp2Proxy
  ];
}
