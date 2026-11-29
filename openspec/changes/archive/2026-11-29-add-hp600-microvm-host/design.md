# Design

## Context

See `proposal.md` for motivation and `specs/` for the behavior contract.

The target is an HP ProDesk 600 G6 Mini (Comet Lake i5-10500T, 8-16 GB RAM, 256 GB NVMe, Intel I219-LM) with a fresh NixOS 26.05 install. The generated `hardware-configuration.nix` already declares ext4 on NVMe, a vfat `/boot` ESP, a swap partition, `nixpkgs.hostPlatform = "x86_64-linux"`, and `boot.kernelModules = [ "kvm-intel" ]`. The installed `configuration.nix` uses systemd-boot with `boot.loader.efi.canTouchEfiVariables = true` and `boot.kernelPackages = pkgs.linuxPackages_latest`.

The repository is currently empty apart from the copied hardware file and OpenSpec metadata. Development happens on a Pop!_OS machine with Nix 2.35 and a usable `/dev/kvm`, which allows the guest to be smoke-tested before the host is touched. Deployment is manual: files are copied to the HP and rebuilt locally.

## Goals / Non-Goals

**Goals:**

- One flake that builds both the `hp600` host and the inline `test` guest.
- Preserve everything the installer got right: bootloader, filesystems, swap, user, locale, timezone.
- Make the first switch as reversible as possible while moving the host to `nixos-unstable`.
- Keep guest networking entirely inside qemu so the host's LAN configuration stays simple.
- Verify the guest on the development machine before rebuilding the HP.

**Non-Goals:**

- Putting the guest on `192.168.10.0/24` (that is the deferred bridge/tap phase).
- Sharing the host `/nix/store` with the guest, virtiofsd, or a writable store overlay.
- Alternative hypervisors, PCI/USB passthrough, graphics, vsock, or multiple guests.
- Secrets management; only public keys belong in the repository.

## Decisions

### Preserve the installed `configuration.nix` instead of authoring a fresh host config

The repository will contain `hosts/hp600/configuration.nix` copied from `/etc/nixos/configuration.nix`, with `hardware-configuration.nix` beside it and the stock `imports = [ ./hardware-configuration.nix ];` intact. Only targeted edits are made: hostname, disabling NetworkManager, enabling flakes, and trimming desktop services if present.

This avoids guessing the bootloader and user account, which are the two things that can make a headless machine unreachable. A from-scratch config would be shorter but would replace facts we can instead preserve.

### One flake, two outputs: `hp600` host and `test-runner`

`flake.nix` pins `nixpkgs` to `nixos-unstable` and sets `microvm.inputs.nixpkgs.follows = "nixpkgs"`. `nixosConfigurations.hp600` imports `microvm.nixosModules.host` and `./hosts/hp600`. `packages.x86_64-linux.test-runner` re-exports the nested guest runner:

```nix
self.nixosConfigurations.hp600.config.microvm.vms.test.config.config.microvm.declaredRunner
```

The double `config` is the shape of the `microvm.vms.<name>.config` option, which contains a full evaluation result. Re-exporting the runner gives a local smoke test without defining a second NixOS configuration.

### Inline declarative guest (`microvm.vms.test.config`)

The host declares the guest directly, so one `nixos-rebuild switch` builds the guest, installs it under `/var/lib/microvms/test`, starts it, and restarts it when its configuration changes. This is the "option A" pattern chosen during exploration.

Alternative: a separate `nixosConfigurations.test` plus `microvm.vms.test.flake = self`. That enables independent `microvm -u test` updates but adds CLI/state bootstrap and a second source of truth. Deferred until there is more than one guest or a need to update guests without rebuilding the host.

### qemu with user-mode networking

qemu is the default hypervisor and has built-in user networking, a serial console, and the fewest prerequisites. The guest interface is `type = "user"` with a fixed MAC and a forward from host `127.0.0.1:2222` to guest port 22. The guest gets `10.0.2.15/24` via slirp DHCP and can open outbound TCP connections; inbound access is only through the forward.

This satisfies the DHCP requirement without touching `br0`, tap interfaces, or the host's default route. The guest is not reachable from other LAN machines, which is acceptable for a test. A bridge/tap configuration is a separate future change.

Alternatives: `type = "tap"` plus a bridge (LAN reachable, host network risk); `macvtap` (LAN reachable but host-to-guest traffic is awkward); cloud-hypervisor (faster, but needs virtiofs for shares and different console handling). All deferred.

### Self-contained guest store image, no `/nix/store` share

With no share whose source is `/nix/store`, microvm.nix builds a read-only erofs store image containing the guest closure and boots from it. There is no virtiofsd service, no 9p mount, and no dependency on the host store being visible inside the guest.

The trade-off is that each guest rebuild regenerates the image and consumes host store space. That is acceptable for a single small guest. Adding a virtiofs store share later is a one-block change plus a `proto = "virtiofs"` choice, once rebuild time matters.

### Guest sizing and state

- 2 vCPUs.
- 1024 MB RAM. `mem = 2048` must be avoided: qemu hangs at exactly 2 GB on the `microvm` machine type.
- A 512 MB ext4 volume mounted at `/var`, created automatically under `/var/lib/microvms/test/var.img`.
- Root filesystem is disposable; only `/var` survives.

No writable store overlay, so Nix builds inside the guest are out of scope and documented as such.

### Host networking: `systemd-networkd` with a static address on `eno1`

The host gets `192.168.10.11/24`, gateway `192.168.10.1`, and DNS `192.168.10.1` on the wired interface. NixOS enables `systemd-resolved` by default with `networking.useNetworkd`, so the `DNS=` value is consumed without extra configuration.

The physical interface is `eno1`, confirmed on the host, and is matched by that exact name rather than a glob. NetworkManager must be disabled in `configuration.nix`; both stacks must not manage the same interface.

No bridge exists in this phase, so no `vm-*` interfaces are matched and the host's default route is unaffected.

### Access: serial autologin for first boot, key-only SSH thereafter

The guest enables sshd with `PermitRootLogin = "prohibit-password"` and the supplied public key, disables password authentication, and opens port 22 in the guest firewall. Serial console autologin is enabled so the first foreground boot can be inspected even if networking fails.

The SSH host key is stored at `/var/lib/ssh/ssh_host_ed25519_key` via `services.openssh.hostKeys`, so it is generated once and survives restarts. NixOS's `sshd-keygen` creates the directory after local filesystems are mounted. Resetting `var.img` resets the identity and produces a one-time client warning.

### Host kernel and bootloader

`configuration.nix` keeps systemd-boot, EFI variable writes, and `pkgs.linuxPackages_latest`. The host layer sets `hardware.enableRedistributableFirmware = true`, which activates the generated microcode line. `boot.kernelModules = [ "kvm-intel" ]` is already present in the hardware file and remains.

`pkgs.linuxPackages_latest` applies only to the host. The inline guest is a separate NixOS evaluation and defaults to nixpkgs' LTS kernel; this is intentional for stability. `boot.loader.systemd-boot.configurationLimit = 10` is added so repeated unstable rebuilds do not fill the ESP.

### First switch is a distro upgrade

The host moves from 26.05 to unstable in the same switch that introduces the static network. `system.stateVersion` stays `26.05`; no state migration is needed. The switch is performed with physical console access, followed by a reboot, and the previous generation remains selectable.

## Risks / Trade-offs

- **Network stack change can strand a headless host** → have monitor/keyboard attached for the first switch; keep the previous generation in the boot menu; verify `192.168.10.11` is outside the router's DHCP pool.
- **Interface name could change after a kernel or firmware update** → keep `eno1` pinned in `hosts/hp600/microvm.nix` and re-check `ip -br link` after kernel upgrades.
- **First switch upgrades the whole system to unstable** → expect a kernel change and reboot; keep `system.stateVersion = "26.05"`; roll back a generation if needed.
- **Guest is not LAN-reachable** → accepted for Phase 1; use `ssh -J root@192.168.10.11 -p 2222 root@127.0.0.1`; bridge/tap is the next change.
- **Guest root is immutable** → no in-guest Nix builds; the SSH host key is persisted on `/var`, so only resetting `var.img` changes it (one-time client warning).
- **Flakes only see git-tracked files when the repository is a git checkout** → copy the tree without `.git`, or `git add -A` before rebuilding, or use `path:.#hp600`.
- **Missing user/key would make the host unreachable** → the user block and authorized keys are an explicit implementation task and must be filled before the first switch.
- **No secrets in the repo** → only public keys are committed; no passwords or private material.

## Migration Plan

1. Create the directory structure, move the existing hardware file into `hosts/hp600/`, and add the copied `configuration.nix`.
2. Fill in the administrative user and public keys; disable NetworkManager; confirm the bootloader lines and locale/timezone.
3. On the development machine, build `.#test-runner` and boot the guest to validate the guest configuration against local KVM.
4. Copy the repository to the host. Ensure flakes are enabled for the first invocation.
5. Run `nixos-rebuild switch --flake .#hp600`, reboot, and verify host address, SSH, `microvm@test`, guest SSH, and `/var` persistence.
6. If host access is lost, select the previous generation in the boot menu, or run `nixos-rebuild --rollback switch` if the host is still reachable.
