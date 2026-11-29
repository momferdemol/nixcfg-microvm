# Tasks

## 1. Flake and host baseline

- [x] 1.1 Create `flake.nix` with `nixpkgs` on `nixos-unstable`, a `microvm` input whose `nixpkgs` follows the host's, and `nixosConfigurations.hp600` importing `./hosts/hp600`; verify `nix eval .#nixosConfigurations.hp600.config.nixpkgs.hostPlatform` returns `"x86_64-linux"`.
- [x] 1.2 Move `hardware-configuration.nix` to `hosts/hp600/hardware-configuration.nix` and add `hosts/hp600/default.nix` importing it; verify `nix eval '.#nixosConfigurations.hp600.config.fileSystems."/".device'` returns the NVMe UUID.
- [x] 1.3 Copy the installed `configuration.nix` to `hosts/hp600/configuration.nix`, set `networking.hostName = \"hp600\"`, disable NetworkManager, enable `nix-command`/`flakes`, enable `services.openssh`, keep systemd-boot with EFI writes, `linuxPackages_latest`, the existing user in `wheel`, locale, and timezone, and add `boot.loader.systemd-boot.configurationLimit = 10`; verify those values with `nix eval` against `boot.loader.systemd-boot.enable`, `services.openssh.enable`, `users.users`, and `time.timeZone`.
- [x] 1.4 Add the administrative user's public key to `configuration.nix`; verify the key appears under the evaluated `users.users.<name>.openssh.authorizedKeys.keys` and that `security.sudo.wheelNeedsPassword` matches the chosen local policy.
- [x] 1.5 Set `hardware.enableRedistributableFirmware = true` and verify `nix eval .#nixosConfigurations.hp600.config.hardware.cpu.intel.updateMicrocode` is `true`.

## 2. Host networking and guest declaration

- [x] 2.1 Add `hosts/hp600/microvm.nix` with `networking.useNetworkd = true` and a static `systemd.network` unit matching `eno1` with `192.168.10.11/24`, gateway `192.168.10.1`, and DNS `192.168.10.1`; verify the unit evaluates and `ip -br link` on the host still shows `eno1`.
- [x] 2.2 Import `microvm.nixosModules.host` in the flake, write `guests/test.nix` with qemu, 2 vCPU, 1024 MB, a user-mode interface, `127.0.0.1:2222 -> 22`, a 512 MB `/var` volume, an SSH host key under `/var/lib/ssh`, DHCP, key-only sshd, serial autologin, and firewall port 22, then declare it as `microvm.vms.test`; verify `nix eval` reports the guest's `mem`, `vcpu`, interface type, and `services.openssh.hostKeys` path, and that `microvm.autostart` contains `test`.
- [x] 2.3 Add `packages.x86_64-linux.test-runner` re-exporting the guest's `microvm.declaredRunner`; verify `nix build .#test-runner` succeeds.
- [x] 2.4 Build the complete host closure with `nix build .#nixosConfigurations.hp600.config.system.build.toplevel`; verify the build succeeds and the result contains the guest runner and systemd units.

## 3. Local guest smoke test

- [x] 3.1 Run the built guest runner from a scratch directory (`/tmp/opencode/microvm-test`) and verify it boots to a root shell on the serial console without a password prompt.
- [x] 3.2 Inside the guest, verify `nproc` reports 2 and `free -m` reports approximately 1024 MB.
- [x] 3.3 Inside the guest, verify the interface has `10.0.2.15/24` and an outbound TCP connection succeeds; from the development machine, verify `ssh -p 2222 root@127.0.0.1` works with the authorized key and that password authentication is refused.
- [x] 3.4 Create a file under `/var` and another outside `/var`, restart the guest, and verify the `/var` file survives while the other file does not.
- [x] 3.5 Record the guest's SSH host key fingerprint with `ssh-keyscan -p 2222 127.0.0.1`, restart the guest, and verify the same fingerprint is presented before and after.

## 4. Deployment documentation

- [x] 4.1 Write `README.md` covering the copy-to-host steps, enabling flakes for the first build, the `git add`/`path:.#hp600` caveat, `nixos-rebuild switch --flake .#hp600`, the required reboot, guest verification commands, persistence check, and generation rollback; verify each quoted command matches the implemented names and paths.
- [x] 4.2 Document the Phase 1 boundaries in `README.md`: guest reachable only through the host forward, no in-guest Nix builds, the SSH host key persists on `/var` and resets only when `var.img` is deleted, and bridge/tap plus `/nix/store` sharing deferred to a later change.

## 5. First host deployment and integration

- [ ] 5.1 Copy the repository, including `flake.lock`, to the HP, place `configuration.nix` and `hardware-configuration.nix` in `hosts/hp600/`, and confirm `nix flake show` (or `nix eval`) resolves `.#hp600` on the host.
- [ ] 5.2 With console access available, run `nixos-rebuild switch --flake .#hp600`, reboot, and verify the host boots the new generation at `192.168.10.11`, reaches the gateway, resolves DNS, and accepts administrative SSH.
- [ ] 5.3 Verify `microvm@test` is active after boot, the guest is reachable with `ssh -p 2222 root@127.0.0.1` on the host, and password authentication is refused.
- [ ] 5.4 Reboot the host and verify the guest starts automatically and a file created under `/var` before the reboot is still present.
- [ ] 5.5 Confirm the previous NixOS generation is listed by `nixos-rebuild list-generations` and remains selectable from the systemd-boot menu.

## Workflow follow-up

- Archive the change after the first host deployment and verification are complete.
