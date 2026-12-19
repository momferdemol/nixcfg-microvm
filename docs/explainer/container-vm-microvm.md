# Container, VM, and MicroVM

All three are ways to run an isolated system on a host, but they draw the
boundary at different places. A container isolates a process; a VM isolates a
whole machine; a MicroVM tries to keep the VM's boundary while making the
machine small enough to treat almost like a container.

## Where the boundary sits

A **container** shares the host kernel. The host schedules its processes, gives
it network and filesystem namespaces, and enforces limits with cgroups. What
looks like an operating system inside is a root filesystem plus processes using
the host kernel. That makes it cheap: it starts in milliseconds, the image is
just files, and many can run on one machine. It also means the kernel is not
part of the isolation. A host kernel vulnerability is a container escape, and a
container cannot run a different kernel or its own kernel modules.

A **VM** gives the guest its own kernel and a virtual machine. The hypervisor
controls virtual CPUs, memory, devices, and the guest's view of the machine.
The guest cannot see the host kernel, so isolation is stronger and the guest
can run an unmodified operating system with its own kernel, modules, and boot
process. The cost is weight: firmware and device emulation, a full OS boot, and
a larger memory and disk footprint. A conventional VM is designed to feel like
a complete PC, which is more machine than most services need.

A **MicroVM** is still a VM. It has its own kernel and boots through a
hypervisor, so the isolation boundary is the same as a VM's. What changes is
the virtual hardware: a minimal device set instead of a PC, no legacy firmware
or PCI emulation, and paravirtualized devices for storage, networking, and
console. The guest kernel is expected to be small and tailored. The result
boots in fractions of a second and carries little overhead, closer to a
container's feel, while keeping the separate-kernel boundary.

## What stands out

- **Isolation:** a container shares the host kernel; a VM and a MicroVM each
  have their own. The MicroVM does not weaken this boundary to get its speed.
- **What you boot:** a container starts processes from an image; a VM boots a
  full operating system; a MicroVM boots an operating system too, but expects
  a lean kernel and minimal userspace.
- **Virtual hardware:** a VM emulates a generic PC; a MicroVM exposes only the
  devices a guest actually needs, usually via virtio or similar
  paravirtualized interfaces.
- **Startup and density:** containers start fastest and pack tightest; MicroVMs
  approach that while paying for a kernel boot; full VMs are slowest and
  heaviest.
- **Operational model:** containers are stateless images with shared kernel
  settings; VMs and MicroVMs are whole systems, so their kernel, init, and
  device configuration are part of the guest and can differ from the host.

## Why this repository uses MicroVMs

The guests here are complete NixOS systems that should not depend on the host
kernel or host store. A container would share both and lose that separation. A
full VM would provide the separation at a heavier cost for a small site. The
MicroVM keeps the guest's own kernel and boot path while staying small enough
to rebuild, recreate, and boot quickly, with devices limited to what the guest
model actually declares: a tap for networking, a console, and persistent
storage.
