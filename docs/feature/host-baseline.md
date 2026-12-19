# Host baseline

## What it provides

Every node imports `nix/modules/host`, which applies a common policy:

- systemd-boot with a ten-generation limit and EFI variables enabled.
- `linuxPackages_latest`, redistributable firmware, and Intel microcode
  activation through the hardware file.
- Nix flakes and `nix-command`.
- Hostname taken from `nodeName`.
- An `operator` account in `wheel`, with key-only SSH and passwordless sudo.
- `sshd` with password authentication disabled and root login disabled.
- NetworkManager disabled in favour of systemd-networkd.
- UTC timezone, `en_US.UTF-8`, and a small CLI package set (`dig`, `fastfetch`,
  `git`, `htop`).
- fastfetch at login.

## Behaviour

`nix/modules/host/default.nix` composes `base.nix`, `network.nix`, and `guests.nix`.
Node directories add only hardware, `system.stateVersion`, and role
enablement, so hosts stay comparable. Administrative keys come from
`nix/lib/keys.nix`.

## Scope

The baseline does not define addresses, bridges, or guests; those are separate
modules fed by the site plan. Each host owns its initial `system.stateVersion`
and does not change it in ordinary updates.
