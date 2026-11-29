# hp600: NixOS host with a declarative microvm

This repository defines the `hp600` NixOS host (HP ProDesk 600 G6 Mini) and one
inline declarative qemu microvm named `test`. Flake outputs:

- `.#hp600` — the NixOS host configuration.
- `.#test-runner` — the guest runner, so the same guest can be booted on any
  x86_64 Linux machine with KVM before the host is touched.

## Layout

```
flake.nix                 # inputs + nixosConfigurations.hp600 + test-runner
flake.lock                # pinned nixpkgs and microvm.nix
guests/test.nix           # the guest NixOS configuration
hosts/hp600/default.nix   # imports hardware, host config, and microvm host bits
hosts/hp600/configuration.nix
hosts/hp600/hardware-configuration.nix
hosts/hp600/microvm.nix   # static networking + microvm.vms.test
```

## What is configured

Host:

- `networking.hostName = "hp600"`, `time.timeZone = "UTC"`,
  `i18n.defaultLocale = "en_US.UTF-8"`.
- Static address `192.168.10.11/24` on `eno1`, gateway and DNS
  `192.168.10.1`, managed by `systemd-networkd`. NetworkManager is disabled.
- systemd-boot with EFI variable writes, `configurationLimit = 10`, and
  `linuxPackages_latest`.
- `services.openssh` enabled, password and keyboard-interactive authentication
  disabled, root login disabled.
- Administrative user `operator` in `wheel` with the public key committed in
  `hosts/hp600/configuration.nix`. `security.sudo.wheelNeedsPassword = false`
  because the account authenticates by key and has no local password.
- Redistributable firmware enabled, which turns on the Intel microcode update
  line in `hardware-configuration.nix`.
- `microvm.vms.test` declared inline; `microvm@test` is wanted by
  `microvms.target`, so it starts with the host.

Guest (`guests/test.nix`):

- qemu, 2 vCPU, 1024 MB RAM.
- `type = "user"` networking: slirp DHCP, `10.0.2.15/24`, outbound TCP.
- Host forward `127.0.0.1:2222` → guest `22`.
- A 512 MB volume mounted at `/var`; the root filesystem is disposable.
- sshd with public-key-only root login; the host key is stored at
  `/var/lib/ssh/ssh_host_ed25519_key`.
- Serial-console autologin for `root` for first-boot inspection.

## Before the first switch

1. Make sure `192.168.10.11` is outside the router's DHCP pool, and keep a
   monitor and keyboard attached for the first switch. The switch replaces the
   network stack and moves the system to `nixos-unstable`.
2. Copy the repository to the HP, including `flake.lock`. The static address
   and sshd do not exist until the first switch, so copy it on removable media
   or over the network to whatever address the fresh install currently has;
   place it at `/etc/nixos`. The host config and hardware file must end up at
   `hosts/hp600/configuration.nix` and `hosts/hp600/hardware-configuration.nix`.
3. On the host, confirm the flake resolves `.#hp600`:

   ```bash
   sudo nix --extra-experimental-features 'nix-command flakes' flake show
   sudo nix --extra-experimental-features 'nix-command flakes' eval --raw .#nixosConfigurations.hp600.config.networking.hostName
   ```

   The second command must print `hp600`.

### Flakes and git

If `/etc/nixos` is a git checkout, Nix only sees **tracked** files. Either stage
everything first:

```bash
git add -A
```

or bypass the git filter with a path flake:

```bash
sudo nixos-rebuild switch --flake 'path:.#hp600' --option experimental-features 'nix-command flakes'
```

The `path:.` form also works for a plain copy that is not a git checkout.

## First switch and reboot

```bash
sudo nixos-rebuild switch --flake .#hp600 --option experimental-features 'nix-command flakes'
sudo reboot
```

`--option experimental-features 'nix-command flakes'` is only needed if flakes
are not already enabled; after the first switch,
`hosts/hp600/configuration.nix` enables them persistently.

The reboot is required: the kernel changes to `linuxPackages_latest`, the
network stack becomes `systemd-networkd`, and the microvm units start at boot.

After the reboot, verify:

```bash
ip -br addr show eno1              # 192.168.10.11/24
ip route show default              # via 192.168.10.1
getent hosts cache.nixos.org       # DNS through 192.168.10.1
systemctl status microvm@test      # active (running)
```

From another machine with the `operator` key:

```bash
ssh operator@192.168.10.11 'sudo -n true && echo sudo-ok'
```

## Guest verification

From the host:

```bash
systemctl status microvm@test
ssh -p 2222 root@127.0.0.1 'nproc; free -m'
ssh -p 2222 root@127.0.0.1 'ip -br addr'
ssh -p 2222 root@127.0.0.1 "timeout 5 bash -c 'exec 3<>/dev/tcp/1.1.1.1/443 && echo outbound-ok'"
ssh -p 2222 root@127.0.0.1 'sshd -T | grep -Ei "^(passwordauthentication|permitrootlogin)"'
```

Expect `2` CPUs, about 1024 MB of RAM (roughly 950–1000 MiB usable in the
guest), `eth0` with `10.0.2.15/24`, successful outbound TCP, and
`PasswordAuthentication no` / `PermitRootLogin prohibit-password`.

Confirm password authentication is refused:

```bash
ssh -o PubkeyAuthentication=no -o PreferredAuthentications=password \
  -p 2222 root@127.0.0.1 true
# root@127.0.0.1: Permission denied (publickey).
```

From another LAN machine, reach the guest through the host:

```bash
ssh -J operator@192.168.10.11 -p 2222 root@127.0.0.1
```

The guest is only reachable through that forward; it is not on
`192.168.10.0/24`.

### Persistence check

```bash
ssh -p 2222 root@127.0.0.1 'echo keep > /var/keep-test; echo drop > /root/drop-test'
sudo systemctl restart microvm@test
ssh -p 2222 root@127.0.0.1 'cat /var/keep-test; cat /root/drop-test'
```

`/var/keep-test` survives while `/root/drop-test` does not. The guest state
lives under `/var/lib/microvms/test/`; deleting `var.img` there also deletes
the guest's SSH host key, so the next connection shows a new fingerprint.

### Guest SSH host identity

```bash
ssh-keyscan -p 2222 127.0.0.1 | ssh-keygen -lf -
```

The fingerprint stays the same across `systemctl restart microvm@test` and host
reboots, because the key is on the persistent `/var` volume.

## Local smoke test before deploying

On this development machine (or any x86_64 Linux with KVM):

```bash
nix build 'path:.#test-runner'
mkdir -p /tmp/microvm-test && cd /tmp/microvm-test
$(readlink -f /path/to/repo/result)/bin/microvm-run
```

The runner boots to a `root@test:~]#` prompt on the serial console via
autologin, and the host forward `127.0.0.1:2222` is available as on `hp600`.
Stop it with `microvm-shutdown` from the same directory.

## Rollback

Each rebuild creates a new generation, and the previous ten are kept by
systemd-boot:

```bash
sudo nixos-rebuild list-generations
sudo nixos-rebuild switch --rollback
```

If the host is unreachable, select the previous generation from the systemd-boot
menu at boot.

## Phase 1 boundaries

- The guest is reachable only through the host forward `127.0.0.1:2222`. It is
  not on the LAN.
- There is no in-guest Nix: the guest has no writable store overlay and no host
  `/nix/store` share.
- `/var` is the only persistent guest path. The SSH host key survives restarts
  and host reboots, and resets only when `var.img` is deleted.
- Bridge/tap networking and sharing `/nix/store` with the guest are deferred to
  a later change.
