{ pkgs }:

# Shared Caddy build with the Route53 DNS-01 plugin so the proxy guests and dev
# guests pin the same plugin version and hash.
pkgs.caddy.withPlugins {
  plugins = [ "github.com/caddy-dns/route53@v1.6.3" ];
  hash = "sha256-3Y62ef07f3MjLjtdYSZqWCMNyPmOYeEW9tb9+PfrjVQ=";
}
