# Tasks

## 1. Site plan and shared constants

- [ ] 1.1 Create `sites/home.nix` with `lan`, `prefixLength`, `gateway`, `bridge`, `app`, `hosts.hp600` (`.11`, `eno1`, empty guests), and `hosts.hp601` (`.13`, `eno1`, empty guests); verify `nix-instantiate --eval --strict sites/home.nix` prints the expected addresses and empty guest maps.
- [ ] 1.2 Add `lib/keys.nix` exporting the administrative public key list; verify `nix-instantiate --eval --strict lib/keys.nix` prints the key, with the host and guest consumers importing this file during their refactors.
- [ ] 1.3 Update the README layout and address section to list `sites/home.nix`, `lib/keys.nix`, hp600 at `192.168.10.11`, hp601 at `192.168.10.13`, and the empty guest inventory; verify every documented address matches `sites/home.nix`.

## 2. Common host layer and hp600 refactor

- [ ] 2.1 Create `modules/host/base.nix` from the current hp600 system settings: bootloader, latest kernel, firmware, flakes, hostname from `nodeName`, operator user with `lib/keys.nix`, sudo, fastfetch, packages, sshd policy, timezone, locale, and NetworkManager disabled; verify the new base module parses with `nix-instantiate --parse` and the moved options are present.
- [ ] 2.2 Create `modules/host/network.nix` from the current `hosts/hp600/microvm.nix` network block, parameterized by `site` and `nodeName`; remove the network block from `hosts/hp600/microvm.nix`, leaving only the existing guest declaration and tap ordering; verify `nix-instantiate --parse modules/host/network.nix` succeeds and the old network block is gone.
- [ ] 2.3 Create `modules/host/default.nix` importing `base.nix` and `network.nix`; refactor `hosts/hp600/default.nix` to import the common host modules, its hardware file, and its remaining `microvm.nix`; verify `nix eval` shows hostname `hp600`, `br0` at `192.168.10.11/24`, `eno1` enslaved to `br0`, gateway and DNS `192.168.10.1`, the operator key, and `microvm.vms.unbound`.
- [ ] 2.4 Refactor `flake.nix` to a `hostDefs`/`mkHost` structure for hp600 only, passing `site` and `nodeName` through `specialArgs` and adding `microvm.nixosModules.host`; keep the explicit `.#unbound-runner` output for now; verify `nix eval .#nixosConfigurations.hp600.config.networking.hostName` and `nix eval .#packages.x86_64-linux.unbound-runner.drvPath` both succeed.
- [ ] 2.5 Remove the duplicate hardware import and installer-template comments from the host config, and delete the old `configuration.nix` once its contents live in `modules/host/base.nix`; verify `nix eval .#nixosConfigurations.hp600.config.system.build.toplevel.drvPath` succeeds and no `./configuration.nix` reference remains.
- [ ] 2.6 Update the README host layout and hp600 sections for `modules/host/`, `hosts/hp600/`, and the new flake imports; verify the documented paths exist and the documented hp600 address matches the evaluated config.

## 3. DNS role and removal of the unbound guest

- [ ] 3.1 Create `roles/dns.nix` with `roles.dns` options for `enable`, `interfaces`, `allowedClients`, `forwarders`, `privateDomains`, `localZones`, `localData`, and `useAsSystemResolver`; implement `services.unbound` with `enableRootTrustAnchor`, `resolveLocalQueries = cfg.useAsSystemResolver`, the access-control mapping, the root forward-zone, and `53/tcp` and `53/udp`; verify `nix-instantiate --parse roles/dns.nix` succeeds.
- [ ] 3.2 Enable `roles.dns` on hp600 with interfaces `127.0.0.1` and `192.168.10.11`, LAN ACL, the three upstreams, `app.d35c.net` private domain and redirect, the `192.168.10.23` local record, and `useAsSystemResolver = false`; verify `nix eval` reports unbound enabled, all three forwarders, the `.11` listener, both DNS firewall ports, and `networking.nameservers` still `192.168.10.1` without `127.0.0.1` prepended.
- [ ] 3.3 Add `wants`/`after = [ "network-online.target" ]` to `systemd.services.unbound` in the role; verify `nix eval` on hp600 shows the unit ordering and the resolver binds only after network-online.
- [ ] 3.4 Remove the old guest: delete `guests/unbound.nix`, remove the `microvm.vms.unbound` declaration and tap ordering from `hosts/hp600/microvm.nix`, delete the now-empty `hosts/hp600/microvm.nix`, and remove `.#unbound-runner` from the flake; verify `grep -rn 'unbound-runner\|vms.unbound\|guests/unbound' --include='*.nix' .` finds nothing outside `openspec/changes/archive`, `grep -rn 'ssh-ed25519' --include='*.nix' .` shows only `lib/keys.nix`, and hp600 no longer has a `microvm.vms.unbound`.
- [ ] 3.5 Update the README DNS section for the resolver at `192.168.10.11`, the three upstreams, the staged `192.168.10.1` cutover, and the old `.12` retirement; include `dig @192.168.10.11 example.com`, TCP, `app.d35c.net`, and `dnssec-failed.org` commands and verify each documented command runs as written in 6.2.
- [ ] 3.6 Verify the generated unbound configuration for hp600 before switching: `nix build .#nixosConfigurations.hp600.config.system.build.toplevel` succeeds; the unbound config contains the `.11` interface, `127.0.0.1`, all three forwarders, and the app redirect; `nix eval` shows `services.unbound.resolveLocalQueries = false` and `networking.nameservers = [ "192.168.10.1" ]`; the firewall opens 53/tcp and 53/udp.

## 4. Guest framework scaffold

- [ ] 4.1 Create `modules/guest/base.nix` with key-only root sshd, host key under `/var/lib/ssh/`, serial root autologin, `dig`/`fastfetch` packages, and firewall port 22; verify with a temporary `nix eval` of a minimal NixOS configuration importing the module and asserting the SSH policy, autologin user, and key.
- [ ] 4.2 Create `modules/guest/lan.nix` declaring the tap interface from `tap`/`guest.mac` and static `eth0` from `guest.address`, `site.prefixLength`, `site.gateway`; verify with the same temporary guest eval that `eth0` has the site address, DHCP is off, and the module contains no `br0` reference.
- [ ] 4.3 Create `modules/host/guests.nix` and `modules/host/tap-attach.nix`, map `site.hosts.${nodeName}.guests` to `microvm.vms` with `site`/`guest`/`tap` `specialArgs` and the host-side bridge attach, and add `guests.nix` to `modules/host/default.nix`; verify with the empty site inventory that hp600 has no `microvm.vms`.
- [ ] 4.4 Add the `mkRunner` helper and generate `<node>-<guest>-runner` packages from `site.hosts.${nodeName}.guests`; verify with the empty inventory that `nix eval .#packages.x86_64-linux` has no `unbound-runner` and no generated guest runner.
- [ ] 4.5 Temporarily add a probe guest entry under hp600 and a minimal `guests/probe/default.nix` importing `modules/guest`; verify `microvm.vms.probe`, its tap service ordering, and the generated `.#hp600-probe-runner` evaluate, then remove the probe entry and directory and verify `git status` is clean for those paths.
- [ ] 4.6 Create `guests/README.md` documenting the guest contract, the `guests/<name>/default.nix` convention, the site entry fields, and the `<node>-<guest>-runner` naming; update the main README guest section; verify the documented example paths and runner name match the framework and the site map stays empty.

## 5. hp601 definition and deferred deployment

- [ ] 5.1 Add `hosts/hp601/default.nix` importing the common host modules, its hardware file, and its own `system.stateVersion`; add hp601 to `hostDefs` in `flake.nix`; verify `nix eval --apply 'builtins.attrNames' .#nixosConfigurations` includes `hp600` and `hp601` without forcing hp601's hardware evaluation.
- [ ] 5.2 Generate `hosts/hp601/hardware-configuration.nix` on hp601 and commit it, or commit a placeholder that fails loudly with a clear message; verify hp600 still evaluates and hp601 either evaluates with hostname `hp601` and `.13` or fails only at the placeholder.
- [ ] 5.3 Leave `roles.dns` disabled on hp601 for now and add a short comment showing how to enable it later; if the hardware file is present verify hp601's evaluated configuration does not enable unbound, otherwise verify the role is absent from `hosts/hp601/default.nix`; verify hp600 still enables unbound.
- [ ] 5.4 Update the README hp601 section with the hardware-file prerequisite, the deferred deployment boundary, and the optional DNS role at `.13`; verify the documented `nixos-rebuild switch --flake .#hp601` step is the only remaining action after the hardware file exists.

## 6. Integration verification

- [ ] 6.1 Verify the final hp600 evaluation has the site address `.11`, the DNS role enabled, no `microvm.vms` entries and no runner package, and the old `.12`/unbound references gone; run `nix build .#nixosConfigurations.hp600.config.system.build.toplevel` successfully.
- [ ] 6.2 Switch hp600 with console access and verify `br0` carries `.11`, `eno1` is a bridge port, SSH works, `dig @192.168.10.11` succeeds over UDP and TCP, `app.d35c.net` answers `.23`, `dnssec-failed.org` returns SERVFAIL, and the host's `resolvectl status` still shows `192.168.10.1`.
- [ ] 6.3 Verify hp601 remains undeployed and that its configuration is ready: if the hardware file exists, `nix eval .#nixosConfigurations.hp601.config.networking.hostName` and a dry build succeed; otherwise confirm the placeholder fails with its documented message and hp600 remains unaffected.
- [ ] 6.4 Verify rollback: `nixos-rebuild list-generations` shows the previous generation, and the previous generation is selectable from the systemd-boot menu; confirm the old unbound guest's `var.img` remains under `/var/lib/microvms/unbound/`.

## Workflow follow-up

- Archive this change after hp600's DNS role and host access are verified.
- When hp601 is prepared, generate its hardware file, switch it, and optionally enable `roles.dns` for `.13`.
- Cut over the host and LAN clients to `.11` in a separate change after the staged resolver is trusted.
- Add the first guest through the documented site entry and `guests/<name>/default.nix` contract when a workload exists.
