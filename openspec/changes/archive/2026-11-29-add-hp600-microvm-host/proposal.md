# Proposal

## Why

A fresh NixOS installation on an HP ProDesk 600 G6 Mini has no declarative configuration and no way to run isolated workloads. We want to evaluate microvm.nix on this host with a reproducible host definition and one disposable test guest, before committing to a larger VM fleet or LAN-visible guest networking.

Doing it now establishes the flake layout, the host/guest boundary, and a verification path while the machine is still a blank slate and mistakes are cheap to roll back.

## What Changes

- Add a `flake.nix` that pins `nixpkgs` to `nixos-unstable` and consumes `microvm.nix` with its `nixpkgs` input following the host's.
- Move the generated `hardware-configuration.nix` into `hosts/hp600/` and add the host's existing `configuration.nix` beside it, preserving the installed bootloader, users, locale, and timezone.
- Define the `hp600` NixOS host with:
  - a static address `192.168.10.11/24`, gateway `192.168.10.1`, on the wired interface via `systemd-networkd`;
  - SSH access for the existing administrative user;
  - the microvm.nix host module, KVM, and microcode updates;
  - one inline declarative guest named `test`, started by systemd and autostarted on boot.
- Define `guests/test.nix` as a minimal NixOS guest:
  - qemu with 2 vCPUs and 1024 MB RAM;
  - qemu user-mode networking with DHCP and a host port forward `127.0.0.1:2222` to guest port 22;
  - a 512 MB persistent `/var` volume and a disposable read-only root;
  - sshd with key-only root access, serial-console autologin for first boot, and a small proof package.
- Add a `test-runner` flake package that exposes the exact guest runner so it can be built and booted on another Linux machine before the host is switched.
- Add a short README covering the copy-to-host workflow, the first rebuild and reboot, guest verification, and rollback.

Out of scope for this change:

- bridge or tap networking that puts the guest on `192.168.10.0/24` (Phase 2);
- sharing the host `/nix/store` with the guest or enabling a writable store overlay;
- cloud-hypervisor, firecracker, or other hypervisors;
- PCI/USB passthrough, graphics, vsock, multiple guests, or secrets management;
- automated remote deployment.

## Capabilities

### New Capabilities

- `microvm-host`: the `hp600` machine is a declaratively managed NixOS host with stable LAN addressing, SSH administration, KVM availability, and a systemd-managed microvm runtime.
- `microvm-guest`: a minimal test guest can be declared inline, built from the host flake, booted under qemu, reached over SSH through a host-side port forward, and rebooted without losing its `/var` state.

### Modified Capabilities

None. This is the project's first capability set.

## Impact

- **Host networking:** the installed network stack is replaced by `systemd-networkd` with a static address. This is the riskiest part of the first switch; the previous NixOS generation remains bootable.
- **Host packages:** Linux moves from 26.05 to `nixos-unstable`, including a kernel change. The existing systemd-boot configuration and filesystem/swap layout are preserved.
- **Storage:** qemu, the guest closure, and the guest's read-only store image are added to the host Nix store; guest state lives under `/var/lib/microvms/test/`.
- **No secrets:** only public keys are added to the repository.
- **Deployment:** files are copied to the host and rebuilt locally; no new remote-deployment tooling is introduced.
