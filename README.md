# hp600: NixOS host with a declarative microvm

This repository defines the `hp600` NixOS host (HP ProDesk 600 G6 Mini) and one
inline declarative qemu microvm named `unbound`. Flake outputs:

- `.#hp600` — the NixOS host configuration.
- `.#unbound-runner` — the guest runner, so the same guest can be booted on any
  x86_64 Linux machine with KVM before the host is touched.

## Layout

```
flake.nix                 # inputs + nixosConfigurations.hp600 + unbound-runner
flake.lock                # pinned nixpkgs and microvm.nix
guests/unbound.nix           # the guest NixOS configuration
hosts/hp600/default.nix   # imports hardware, host config, and microvm host bits
hosts/hp600/configuration.nix
hosts/hp600/hardware-configuration.nix
hosts/hp600/microvm.nix   # static networking + microvm.vms.unbound
```

## What is configured

Host:

- `networking.hostName = "hp600"`, `time.timeZone = "UTC"`,
  `i18n.defaultLocale = "en_US.UTF-8"`.
- A `systemd-networkd` bridge `br0` carries the static address
  `192.168.10.11/24`, gateway and DNS `192.168.10.1`. The wired port `eno1`
  is only a bridge member and holds no address of its own. NetworkManager is
  disabled, so `systemd-networkd` is the only network stack.
- systemd-boot with EFI variable writes, `configurationLimit = 10`, and
  `linuxPackages_latest`.
- `services.openssh` enabled, password and keyboard-interactive authentication
  disabled, root login disabled.
- Administrative user `operator` in `wheel` with the public key committed in
  `hosts/hp600/configuration.nix`. `security.sudo.wheelNeedsPassword = false`
  because the account authenticates by key and has no local password.
- Redistributable firmware enabled, which turns on the Intel microcode update
  line in `hardware-configuration.nix`.
- `microvm.vms.unbound` declared inline; `microvm@unbound` is wanted by
  `microvms.target`, so it starts with the host.

Guest (`guests/unbound.nix`):

- qemu, 2 vCPU, 1024 MB RAM.
- A `type = "tap"` interface `vm-unbound` with MAC `02:00:00:00:00:01`. The
  runner's `tap-up` attaches it to the host bridge `br0`, so the guest is a
  port on the LAN segment.
- Static `192.168.10.12/24` on `eth0`, gateway and DNS `192.168.10.1`, with
  DHCP disabled. The guest is reached directly at `192.168.10.12:22`; there is
  no host port forward.
- unbound as a forwarding resolver on `192.168.10.12:53` and `127.0.0.1:53`.
  It forwards the root zone to `1.1.1.1` and `9.9.9.9`, validates DNSSEC with
  a root trust anchor, allows queries from localhost and `192.168.10.0/24`,
  and answers `app.d35c.net` with `192.168.10.23`.
- DNS (`53/tcp`, `53/udp`) open on the guest firewall alongside SSH.
- A 512 MB volume mounted at `/var`; the root filesystem is disposable.
- sshd with public-key-only root login; the host key is stored at
  `/var/lib/ssh/ssh_host_ed25519_key`.
- Serial-console autologin for `root` for first-boot inspection.

## Before the first switch

1. Make sure `192.168.10.11` is outside the router's DHCP pool, and keep a
   monitor and keyboard (or serial console) attached for the first switch. The
   switch replaces the network stack and moves the system to `nixos-unstable`.
   It also moves the host address from `eno1` to `br0`, so `eno1` loses its
   address; if the bridge fails to come up the host is unreachable over SSH.
   The previous generation stays in the boot menu, so a bad switch is
   recoverable from the console.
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
ip -br addr show br0               # 192.168.10.11/24
networkctl status br0              # configured; eno1 and vm-unbound attached
ip -br addr show eno1              # UP with no IPv4 address
ip -d link show eno1               # master br0
ip route show default              # via 192.168.10.1
getent hosts cache.nixos.org       # DNS through 192.168.10.1
systemctl status microvm-tap-interfaces@unbound  # active (exited)
systemctl status microvm@unbound      # active (running)
```

If `br0` did not come up, log in on the console and either inspect
`networkctl status br0` / `journalctl -u systemd-networkd` or boot the
previous generation from the systemd-boot menu.

From another machine with the `operator` key:

```bash
ssh operator@192.168.10.11 'sudo -n true && echo sudo-ok'
```

## Guest verification

From the host:

```bash
systemctl status microvm@unbound
ssh root@192.168.10.12 'nproc; free -m'
ssh root@192.168.10.12 'ip -br addr'
ssh root@192.168.10.12 "timeout 5 bash -c 'exec 3<>/dev/tcp/1.1.1.1/443 && echo outbound-ok'"
ssh root@192.168.10.12 'sshd -T | grep -Ei "^(passwordauthentication|permitrootlogin)"'
```

Expect `2` CPUs, about 1024 MB of RAM (roughly 950–1000 MiB usable in the
guest), `eth0` with `192.168.10.12/24`, successful outbound TCP through
`192.168.10.1`, and `PasswordAuthentication no` / `PermitRootLogin
prohibit-password`.

Confirm password authentication is refused:

```bash
ssh -o PubkeyAuthentication=no -o PreferredAuthentications=password \
  root@192.168.10.12 true
# root@192.168.10.12: Permission denied (publickey).
```

From another machine on `192.168.10.0/24`, reach the guest directly:

```bash
ssh root@192.168.10.12
```

The guest is a LAN peer, so no port forward or SSH jump host is involved.

### DNS resolver

The guest is staged as a resolver and nothing uses it yet: the hp600 host and
LAN clients still resolve through `192.168.10.1`. From a machine on
`192.168.10.0/24` with `dig`, query the guest directly:

```bash
dig @192.168.10.12 example.com        # UDP, forwarded to 1.1.1.1/9.9.9.9
dig +tcp @192.168.10.12 example.com   # same query over TCP
dig @192.168.10.12 app.d35c.net       # 192.168.10.23 from the local zone
dig @192.168.10.12 dnssec-failed.org  # status: SERVFAIL
ssh root@192.168.10.12 'dig @127.0.0.1 example.com'
```

Public-name lookups need `br0` to have an uplink. `app.d35c.net` is answered
from the local redirect zone whether or not an uplink exists. DNSSEC is
validated with the root trust anchor, so a name with a broken signature
returns SERVFAIL instead of an unvalidated answer. The host's
`resolvectl status` still lists `192.168.10.1`, and the router's DHCP
configuration is untouched; the cutover is a separate change.

### Persistence check

```bash
ssh root@192.168.10.12 'echo keep > /var/keep-test; echo drop > /root/drop-test'
sudo systemctl restart microvm@unbound
ssh root@192.168.10.12 'cat /var/keep-test; cat /root/drop-test'
```

`/var/keep-test` survives while `/root/drop-test` does not. The guest state
lives under `/var/lib/microvms/unbound/`; deleting `var.img` there also deletes
the guest's SSH host key, so the next connection shows a new fingerprint.

### Guest SSH host identity

```bash
ssh-keyscan 192.168.10.12 | ssh-keygen -lf -
```

The fingerprint stays the same across `systemctl restart microvm@unbound` and host
reboots, because the key is on the persistent `/var` volume.

## Local smoke test before deploying

On this development machine (or any x86_64 Linux with KVM), the runner now
needs a bridge named `br0`:

```bash
nix build 'path:.#unbound-runner'

# Provide the bridge the runner's tap-up attaches vm-unbound to.
sudo ip link add name br0 type bridge
sudo ip link set br0 up
# Any unused address in the guest's /24; .11 is the real hp600, so pick
# something else when this machine is already on that LAN.
sudo ip addr add 192.168.10.30/24 dev br0

# Optional: give br0 an uplink so the guest has LAN/Internet access.
# sudo ip link set <uplink> master br0

sudo $(readlink -f /path/to/repo/result)/bin/tap-up
mkdir -p /tmp/microvm-unbound && cd /tmp/microvm-unbound
sudo $(readlink -f /path/to/repo/result)/bin/microvm-run
```

`tap-up` creates the tap owned by the `microvm` user (as the hp600 host does).
On a machine without that account, create it first (for example
`sudo useradd --system --no-create-home microvm`) or create the tap manually.

If the development machine is already on `192.168.10.0/24`, the `/24` bridge
address adds a second route to that subnet. Scope it to the guest instead:

```bash
sudo ip addr replace 192.168.10.30/32 dev br0
sudo ip route replace 192.168.10.12/32 dev br0
```

The runner boots to a `root@unbound:~]#` prompt on the serial console via
autologin, and the guest answers at `ssh root@192.168.10.12`. Booting and SSH
only need the local `br0`; outbound LAN or Internet access needs an uplink
enslaved to `br0` and is not required for boot or SSH checks.

Stop the guest with `microvm-shutdown` from the same directory, then clean up:

```bash
sudo $(readlink -f /path/to/repo/result)/bin/tap-down
sudo ip link delete br0
```

## Rollback

Each rebuild creates a new generation, and the previous ten are kept by
systemd-boot:

```bash
sudo nixos-rebuild list-generations
sudo nixos-rebuild switch --rollback
```

If the host is unreachable, select the previous generation from the systemd-boot
menu at boot. A generation from before the bridge change restores the
`192.168.10.11/24` address on `eno1` and the user-mode guest networking.

## Current boundaries

- The guest is a LAN peer at `192.168.10.12:22`, reached directly with no host
  port forward or jump host.
- There is no in-guest Nix: the guest has no writable store overlay and no host
  `/nix/store` share.
- `/var` is the only persistent guest path. The SSH host key survives restarts
  and host reboots, and resets only when `var.img` is deleted.
- Sharing `/nix/store` with the guest is deferred to a later change.
