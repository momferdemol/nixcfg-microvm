# Guest baseline

## What it provides

`modules/guest` is the host-agnostic envelope shared by every guest:

- key-only root SSH using the administrative keys from `lib/keys.nix`;
- an SSH host key under `/var/lib/ssh`, so the guest identity survives
  restarts;
- root login by key, with password and keyboard-interactive authentication
  disabled;
- serial console autologin as root, so a first boot is inspectable without
  networking;
- one tap interface declared with the MAC from the site entry and configured by
  DHCP;
- hostname taken from the guest name;
- firewall port 22 for SSH;
- `dig` and `fastfetch`, with fastfetch at login.

## Behaviour

`modules/guest/default.nix` composes `base.nix` and `lan.nix`. `lan.nix` reads
the host-supplied `guest` and `tap`; the guest knows only its tap, while the
host owns the bridge attachment. Address, default route, and DNS come from the
LAN DHCP lease.

## Scope

The baseline does not choose a hypervisor or resources; each guest definition
sets its own microvm resources and state version. It does not provide in-guest
Nix or a shared store.
