# Proposal

## Why

The hp600 host is intended to be a small LAN server, and DNS for the LAN is currently provided by a separate unbound VM on Proxmox. Moving that role into the single declarative microvm makes the resolver part of the same flake, removes a separate VM from the critical path, and reproduces a configuration that is already known to work.

## What Changes

- Rename the `test` guest to `unbound` everywhere: `guests/test.nix` becomes `guests/unbound.nix`, the guest hostname becomes `unbound`, the tap becomes `vm-unbound`, the microvm becomes `microvm.vms.unbound`, the host tap unit becomes `microvm-tap-interfaces@unbound`, and the runner output becomes `.#unbound-runner`. **BREAKING** for anything referring to the old `test` names.
- Add `services.unbound` to the guest as a forwarding resolver: forward the root zone to `1.1.1.1` and `9.9.9.9`, validate DNSSEC, allow queries from localhost and `192.168.10.0/24`, and keep the existing `app.d35c.net` redirect to `192.168.10.23`.
- Listen on `127.0.0.1` and `192.168.10.12` explicitly, avoiding a bind conflict with the guest's systemd-resolved stub.
- Open DNS (`53/tcp` and `53/udp`) on the guest firewall alongside the existing SSH port.
- Keep the guest's static address `192.168.10.12/24`, its 2 vCPU / 1024 MB sizing, its persistent `/var` volume, its key-only SSH policy, and its serial console.
- Do not cut over clients. The hp600 host and LAN clients continue to use `192.168.10.1`; a follow-up change points the router and host at the guest and retires the Proxmox VM.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `microvm-guest`: the guest is renamed from `test` to `unbound` and gains a DNS resolver requirement covering listening interfaces, LAN access control, forwarding upstreams, DNSSEC validation, the local redirect zone, and the DNS firewall rule.
- `microvm-host`: guest, tap, and service identifiers in the host requirements change from `test`/`vm-test`/`microvm@test` to `unbound`/`vm-unbound`/`microvm@unbound`; the host's own DNS resolver remains `192.168.10.1`.

## Impact

- `guests/test.nix` -> `guests/unbound.nix` (rename plus unbound service).
- `hosts/hp600/microvm.nix` (guest module reference and tap service name).
- `flake.nix` (`.#test-runner` -> `.#unbound-runner`).
- `README.md` (guest name, runner name, verification commands, and the staged-DNS boundary).
- `openspec/specs/microvm-guest/spec.md` and `openspec/specs/microvm-host/spec.md` via the delta specs.
- The Proxmox host, its unbound VM, the router DHCP configuration, and LAN client configuration are explicitly untouched.
