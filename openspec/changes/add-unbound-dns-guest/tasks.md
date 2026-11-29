# Tasks

## 1. Rename the guest to unbound

- [x] 1.1 Move `guests/test.nix` to `guests/unbound.nix`, point `hosts/hp600/microvm.nix` at `microvm.vms.unbound`, and rename the tap drop-in to `microvm-tap-interfaces@unbound`; verify no stale `vms.test`, `microvm@test`, `microvm-tap-interfaces@test`, `vm-test`, or `test-runner` references remain outside `openspec/changes/archive` with `grep -rn`.
- [x] 1.2 Change the guest hostname to `unbound`, the tap `id` to `vm-unbound`, and the `microvm.binScripts.tap-up` bridge attach to `vm-unbound`; verify with `nix eval` that the guest hostname and interface id are `unbound` and `vm-unbound`.
- [x] 1.3 Rename the flake output `.#test-runner` to `.#unbound-runner` and update README references to the guest and runner; verify `nix eval .#packages.x86_64-linux.unbound-runner.drvPath` succeeds and the old attribute no longer evaluates.

## 2. Run unbound in the guest

- [x] 2.1 Add `services.unbound` with `enableRootTrustAnchor = true`, explicit interfaces `127.0.0.1` and `192.168.10.12`, access control for `127.0.0.0/8` and `192.168.10.0/24`, the root-zone forwarders `1.1.1.1` and `9.9.9.9`, `qname-minimisation`, and the `app.d35c.net.` redirect to `192.168.10.23`; verify the generated config with `nix eval` and that `nix build .#unbound-runner` succeeds.
- [x] 2.2 Add `53/tcp` and `53/udp` to the guest firewall alongside `22/tcp`; verify `nix eval` reports both DNS protocols in `networking.firewall.allowedTCPPorts` / `allowedUDPPorts`.
- [x] 2.3 Update the README guest section with the resolver's address, forwarders, DNSSEC behavior, the `app.d35c.net` record, and the staged boundary (host and LAN still use `192.168.10.1`); verify each documented `dig` command runs as written against `.12`.

## 3. Verify the staged resolver

- [x] 3.1 Boot `microvm@unbound` (or the `.#unbound-runner` on a machine with `br0` and an uplink) and verify `eth0` has `192.168.10.12/24`, SSH answers, and `ss -lntup` shows unbound on port 53.
- [x] 3.2 From the host, verify `dig @192.168.10.12 example.com` resolves, the same query over TCP resolves, `dig @192.168.10.12 app.d35c.net` returns `192.168.10.23`, and `dig @192.168.10.12 dnssec-failed.org` returns SERVFAIL.
- [x] 3.3 Verify the guest's own lookup path with `dig @127.0.0.1 example.com` inside the guest and confirm `resolvectl status` or `/etc/resolv.conf` shows the local resolver as intended.
- [x] 3.4 Confirm no cutover happened: the host's `resolvectl status` and default route still use `192.168.10.1`, the router DHCP configuration is untouched, and the Proxmox unbound VM is still running.
- [x] 3.5 Restart `microvm@unbound` and verify DNS answers again afterward, and confirm the previous host generation is still selectable for rollback.

## Workflow follow-up

- Archive the change after the staged resolver has been verified.
- Plan the separate cutover change to point the router and host at the resolver, decide whether to keep `.12` or move to `.10`, and retire the Proxmox VM.
