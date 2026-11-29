# Tasks

## 1. Host bridge and addressing

- [x] 1.1 In `hosts/hp600/microvm.nix`, add a systemd-networkd bridge netdev `br0`, move `192.168.10.11/24`, gateway `192.168.10.1`, and DNS `192.168.10.1` from `eno1` to `br0`, and configure `eno1` only as a bridge port. Verify with `nix eval --json` that `systemd.network.networks."10-br0".address` contains `192.168.10.11/24` and `networks."10-eno1"` has no address.
- [x] 1.2 Order `microvm-tap-interfaces@test` after `network-online.target` (with a matching `wants`) so `br0` is configured before the tap is attached. Verify by evaluating `systemd.services."microvm-tap-interfaces@test".after` and confirming it contains `network-online.target`.
- [x] 1.3 Update the README host sections to describe `br0`, the `eno1` bridge port, the console/rollback warning, and the `ip -br addr show br0` / `networkctl status br0` checks. Verify every documented command matches the evaluated network configuration.

## 2. Guest tap and LAN configuration

- [x] 2.1 In `guests/test.nix`, replace the `type = "user"` interface with a `type = "tap"` interface named `vm-test` using MAC `02:00:00:00:00:01`, and remove `microvm.forwardPorts`. Verify by evaluating `microvm.interfaces` and confirming `forwardPorts` is empty.
- [x] 2.2 Extend `microvm.binScripts.tap-up` with an `ip link set dev vm-test master br0` step, then build the runner and confirm its `bin/tap-up` contains the attach command. Verify with `nix build` and a grep of the generated script.
- [x] 2.3 Configure the guest with DHCP disabled, static `192.168.10.12/24` on `eth0`, default gateway `192.168.10.1`, and nameserver `192.168.10.1`. Verify by evaluating the guest's `networking.useDHCP`, interface addresses, default gateway, and nameservers.
- [x] 2.4 Confirm the existing sshd key-only root policy and the guest firewall's TCP 22 allowance are unchanged. Verify by evaluating the guest's `services.openssh.settings` and `networking.firewall.allowedTCPPorts`.
- [x] 2.5 Update the README guest sections to remove the `2222` forward, use `ssh root@192.168.10.12`, and describe the tap/LAN path. Verify each documented guest command against the evaluated guest configuration.

## 3. Portable runner

- [x] 3.1 Build `.#test-runner` and confirm it contains `bin/tap-up` with the `br0` attach step and no reference to the `2222` forward. Verify with `nix build 'path:.#test-runner'` and inspect `result/bin`.
- [x] 3.2 Update the README local smoke test to create a `br0` bridge, run `tap-up`, then `microvm-run`, and note that outbound LAN access needs an uplink while boot and SSH do not. Verify the documented sequence on a KVM-capable machine or record precisely which step could not be exercised.

## 4. Integration verification on hp600

- [x] 4.1 Confirm `192.168.10.12` is outside the router's DHCP pool and no other device answers there before deployment. Verify with a ping/ARP check from the current LAN.
- [x] 4.2 Build the host configuration before switching and confirm the new host and runner evaluate without `forwardPorts` assertions. Verify with `nix build` for the hp600 toplevel and `.#test-runner`.
- [ ] 4.3 Switch the host with console access, then verify `br0` carries `192.168.10.11/24`, `eno1` has `br0` as master with no IPv4 address, and the default route and DNS use `192.168.10.1`.
- [ ] 4.4 Verify `microvm-tap-interfaces@test` completed before `microvm@test`, the `vm-test` tap is up and attached to `br0`, and the guest answers at `192.168.10.12`. Check with `systemctl status`, `ip -d link show vm-test`, and `ping 192.168.10.12`.
- [ ] 4.5 Verify key-based root SSH works at `192.168.10.12:22` from the host and another LAN machine, password authentication is refused, and outbound TCP from the guest succeeds. Verify with `ssh`, an explicit password-auth attempt, and a public TCP connection.
- [ ] 4.6 Verify persistence and identity survive a guest restart: a file under `/var` remains, a file under `/root` disappears, and the SSH host fingerprint is unchanged. Verify by restarting `microvm@test` and rechecking all three.

## Workflow follow-up

- Archive the change after deployment verification and project review are complete.
- Verify the archived result updates both `microvm-host` and `microvm-guest` specs.
