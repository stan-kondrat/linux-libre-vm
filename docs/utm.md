# Running in UTM on macOS (Apple Silicon)

The arm64 build runs as a UTM virtual machine with hardware virtualization
(QEMU backend + Apple Hypervisor.framework). Everything is scripted with
tools that ship with macOS and UTM — no Homebrew, no standalone QEMU:

| Tool | Where it comes from | Used for |
|------|---------------------|----------|
| `osascript` | macOS | UTM AppleScript API: create and configure the VM |
| `utmctl` | `/Applications/UTM.app/Contents/MacOS/utmctl` | start / stop / status / delete |
| `python3` | macOS (Xcode Command Line Tools) | serial console, interactive and scripted (`vm/serial-exec.py`) |

x86_64 images can only be emulated on Apple Silicon (slow); this runner is arm64 only.
To run with plain QEMU instead (on Linux, or inside a Linux build VM), see
[qemu.md](qemu.md): same commands, `make qemu-*` instead of `make utm-*`.

## What the build produces

| File | Local build | Release asset |
|------|-------------|---------------|
| Kernel (gzip-compressed arm64 `Image`) | `sources-build/arm64/linux-libre/arch/arm64/boot/Image.gz` | `linux-libre-vmlinuz-arm64` |
| Root filesystem (raw ext4, **no partition table**, 256 MB) | `disks/disk-arm64.img` | `linux-libre-vm-arm64.img` |

No bootloader and no initrd: the kernel is booted directly with
`root=/dev/vda rw console=ttyAMA0`. The arm64 kernel has no PCI support, so
the disk and network must be **virtio-mmio** devices (`virtio-blk-device`,
`virtio-net-device`), and the console is the PL011 UART (`ttyAMA0`).

## Quick start

Requirements: UTM 5.x in `/Applications` (tested with 5.0.4 and 5.0.6). The first run asks
"*Terminal* wants to control *UTM*" (Automation) — allow it.

```bash
make utm-test-alpine   # optional: check the runner works on this Mac
make utm-create        # VM "linux-libre-default" in vm_tmp/linux-libre-default, latest release
make utm-start
make utm-console       # serial console; Ctrl-] quits (the VM keeps running)
make utm-list          # all UTM VMs: name, status, bundle path
make utm-delete
```

### Kernel and disk: release or local build

Nothing has to be built: by default `create` downloads the latest
[GitHub release](https://github.com/stan-kondrat/linux-libre-vm/releases)
with `vm/release.sh`. The files are checked against the release's
`SHA256SUMS` and cached in `vm/cache/release/<tag>/` (git-ignored), so later
VMs are created offline. Keep that directory: the VM boots its kernel from
there.

```bash
make releases                               # published releases, and which are cached
make utm-create VM_RELEASE=v1.0             # a given release (default: latest)
make utm-create VM_SOURCE=local             # this repo's build output (built on Linux)
make utm-create UTM_KERNEL=Image.gz UTM_DISK=disk.img   # any files
```

`vm.sh` remembers the choice: for a release VM, `vm.sh recreate` creates it
again from the newest release (or the pinned `VM_RELEASE`); for a local one,
from the rebuilt image. Set `GH_TOKEN` if the GitHub API rate limit is hit,
and `VM_REPO=owner/repo` to download from a fork.

The Linux build targets need a Linux host; on macOS only the `utm-*` targets
are usable.

### VM directory and shared folder

Everything for a VM lives in one directory, `VM_DIR` (default `vm_tmp/linux-libre-default`,
git-ignored), not in UTM's own storage:

```
vm_tmp/linux-libre-default/
├── linux-libre-default.utm/   UTM bundle: config.plist + Data/<disk>.qcow2 (UTM runs it in place)
├── shared/                    shared with the guest, mounted at /mnt/shared
└── vm.sh                      management script for this VM (generated)
```

`vm.sh` runs `vm/utm.sh` (on macOS) or `vm/qemu.sh` (elsewhere; `RUNNER=utm|qemu`
chooses) with `VM_DIR` set to its directory and the kernel/disk it was created
with, stored relative to the repo. So it works from any directory, and in a
Linux build VM that mounts the repo at another path:

```bash
vm_tmp/linux-libre-default/vm.sh help       # also: version
vm_tmp/linux-libre-default/vm.sh start
vm_tmp/linux-libre-default/vm.sh console
vm_tmp/linux-libre-default/vm.sh recreate   # after rebuilding the disk image
```

The VM is named after the directory. More VMs side by side:
`make utm-create utm-start VM_DIR=vm_tmp/vm2`. `make utm-delete` removes the
bundle but never `shared/`.

Inside the guest the folder is mounted at boot (runit stage 1) when the kernel
has 9p support, which the image's kernel config enables. By hand:

```bash
mount -t 9p -o trans=virtio,version=9p2000.L share /mnt/shared
```

### Script interface

`make utm-*` wraps `vm/utm.sh`, which can also be used directly:

```bash
VM_DIR=vm_tmp/vm2 KERNEL=Image.gz DISK=disk-arm64.img vm/utm.sh create
VM_DIR=vm_tmp/vm2 vm/utm.sh start
VM_DIR=vm_tmp/vm2 vm/utm.sh exec 'uname -a' 'df -h'   # log in as root, run, print
```

| Variable | Default | Meaning |
|----------|---------|---------|
| `VM_DIR` | — (`make`: `vm_tmp/linux-libre-default`) | directory for the bundle and `shared/`; unset = UTM's own storage, no sharing |
| `NAME` | basename of `VM_DIR`, else `linux-libre-arm64` | VM name in UTM |
| `SHARE` | `VM_DIR/shared` | host folder shared with the guest; empty = no sharing |
| `VM_SOURCE` | `release` | where `create` gets kernel + disk: `release` (download) or `local` (build output) |
| `VM_RELEASE` | `latest` | release tag for `VM_SOURCE=release` |
| `KERNEL` | from `VM_SOURCE` | kernel image; set it to use any file |
| `INITRD` | — | optional initrd |
| `DISK` | from `VM_SOURCE` | raw disk image, copied into the VM, attached as `/dev/vda` |
| `APPEND` | `root=/dev/vda rw console=ttyAMA0` | kernel command line |
| `MEM` / `CPUS` | `256` / `1` | RAM (MiB) / cores (the kernel is built without SMP) |
| `NET` | `shared` | UTM network mode: `shared`, `emulated`, `host`, `none` |
| `BALLOON` | `1` | `1` = balloon with free page reporting ([Host memory](#host-memory-balloon-and-free-page-reporting)); `0` = none |
| `TIMEOUT` | `60` | seconds `exec` waits for boot + commands |

**In the guest**, the serial console opens straight into a root bash (no
password), and the `dhcpcd` runit service configures `eth0` by DHCP from UTM's
shared network at boot.

**The disk is a copy.** UTM imports `DISK` into the VM bundle (as qcow2, in
`VM_DIR/<name>.utm/Data/`).
After rebuilding the image, run `make utm-recreate` to pick it up; changes
made inside the VM are not written back to `disks/disk-arm64.img`.

## SSH

The images run an OpenSSH server (root, key login only) with no keys in the
image: add yours to `/root/.ssh/authorized_keys` on the serial console first
(see the README's SSH section). UTM's shared network makes the guest
reachable from the Mac at its DHCP address:

```bash
make utm-start utm-console         # add the key, `ip addr` shows the address; Ctrl-] leaves
ssh root@<guest address>
```

## Host memory: balloon and free page reporting

Without a balloon, every page the guest has touched once stays resident in
the QEMU process: after a memory-heavy job (a big build, a large Node heap)
QEMU keeps those gigabytes although the guest has freed them, and macOS can
only compress or swap them.

`create` therefore adds a virtio-balloon device with **free page reporting**:
the guest kernel (`CONFIG_VIRTIO_BALLOON`, which selects
`CONFIG_PAGE_REPORTING`) tells QEMU about large free blocks (4 MiB and up)
a few seconds after they are freed, and QEMU discards them. The same device
could also inflate/deflate on request from the host; the scripts do not use
that. It only returns memory to the Mac: it adds no RAM to the guest and does
not help against OOM inside the VM.

- The device is `virtio-balloon-device` (mmio) in the QEMU additional
  arguments. UTM's "Balloon Device" setting adds a PCI device, which this
  kernel cannot see; leave it off.
- A kernel without the driver ignores the device, so older images still boot.
  An existing VM gets the device only with `recreate`.
- `BALLOON=0 vm.sh recreate` (or `make utm-recreate BALLOON=0`) creates the
  VM without it, to compare.
- Memory the guest keeps in its page cache is not free and is not reported.
  To hand it back after a job: `sync; echo 3 > /proc/sys/vm/drop_caches`.

Check in the guest that the driver is bound and reporting was negotiated
(feature bit 5 is `VIRTIO_BALLOON_F_REPORTING`):

```bash
for d in /sys/bus/virtio/drivers/virtio_balloon/virtio*; do cut -c6 "$d/features"; done   # 1
```

On the Mac, compare the QEMU process's memory (Activity Monitor, *Memory*
column, or `footprint -p <pid>`) after the job and a minute of idle, with
and without the balloon.

**Not yet verified on macOS:** QEMU releases reported pages with
`madvise(MADV_DONTNEED)`; on Linux that frees them at once, on Darwin it is
only a hint, so whether the footprint actually shrinks under
Hypervisor.framework is still to be measured.

## How it works

The VM is created through UTM's AppleScript API with these settings:

- QEMU backend, `aarch64`, machine `virt`, hypervisor on, UEFI off, no display
- directory sharing: VirtFS, with the shared folder set through `update registry`
- one serial port on a host pseudo-TTY (becomes the guest's PL011 `ttyAMA0`)
- network card `virtio-net-device` in UTM's shared (NAT) mode
- drives with interface "none" (UTM attaches no guest device to them):
  - `DISK`, imported into the bundle
  - without a shared folder, `KERNEL` and `INITRD` as **removable** drives, so UTM keeps a sandbox bookmark to the original files
- with a shared folder, `KERNEL` and `INITRD` copied into it as `.vm-boot/kernel` and `.vm-boot/initrd`, which QEMU can read through the folder's access
- QEMU additional arguments:
  `-kernel … -append "…" [-initrd …] -device virtio-blk-device,drive=drive<disk-id>`
  `-device virtio-9p-device,fsdev=virtfs0,mount_tag=share` (mmio 9p on UTM's VirtFS backend)
  `-device virtio-balloon-device,free-page-reporting=on` (unless `BALLOON=0`)

With `VM_DIR`, the VM is then exported to `VM_DIR/<name>.utm`, UTM's copy is
deleted, and the exported bundle is opened, so UTM registers it in place.

UTM adds its own devices as well (USB controllers, virtio-serial, virtio-rng on
PCI). The kernel ignores them because it has no PCI support.

### UTM behaviours this relies on

Found while building the runner with UTM 5.0.4, still true in 5.0.6:

| Behaviour | Consequence |
|-----------|-------------|
| `make new virtual machine` with a full configuration fails (`-1700 Can't make … into type qemu configuration`) | Create with `{name, architecture}` only, then `update configuration` |
| Each additional-argument string is split on whitespace | The `-append` value is wrapped in `"…"`; paths must not contain spaces |
| `file urls` on an additional argument do **not** let QEMU read that file (`could not load kernel`) | Kernel/initrd are read from the shared folder, or added as removable drives, which grants read access |
| Removable-drive bookmarks can be lost (seen after UTM or the Mac restarted); QEMU then fails with `could not load kernel`, both from `start` and from the UTM app | With a shared folder, `start` copies a kernel/initrd read that way into `SHARE/.vm-boot` and points `-kernel`/`-initrd` there; a file in the VM's own bundle is not readable either |
| A file given with `-drive` in additional arguments is not writable (`Operation not permitted`) | The disk is imported as a UTM drive instead |
| The bare word `none` means directory share mode `none` | Drive interface "none" is written as `«constant QeDiQdIN»` |
| Drive IDs appear as `drive<ID>` on the QEMU command line | Our `virtio-blk-device` refers to the imported disk that way |
| `utmctl attach` prints "attach command is not implemented yet!" and the pty path | `utm-console` opens the pty with `vm/serial-exec.py --interactive` instead |
| New VMs always go into UTM's container; `export` writes a bundle anywhere, and opening a `.utm` registers it where it is | `create` exports to `VM_DIR` and reopens it from there |
| Neither the scripting interface nor `utmctl list` report where a VM's bundle is; UTM's registry is inside its sandbox container | `list` finds bundles under `vm_tmp/` (or `LIST_DIRS`) and matches them to VMs by the UUID in `config.plist`; any other VM is shown as "(UTM storage)" |
| `utmctl delete` on a VM registered in place deletes its bundle files too | `delete` never touches `VM_DIR/shared`, which is outside the bundle |
| The QEMU shared folder is not in the configuration but in the registration; `update registry with {folder}` sets it | Set after the VM is registered from `VM_DIR` |
| VirtFS mode adds `-fsdev local,id=virtfs0,…` and a PCI `virtio-9p-pci` device | We add `virtio-9p-device` on the same `virtfs0`, since the kernel has no PCI |

## Alpine smoke test

`make utm-test-alpine` (`vm/alpine-test.sh`) checks the runner without our
build. It uses Alpine Linux 3.24.2 netboot files for aarch64: `vmlinuz-virt`
and `initramfs-virt`, about 20 MB, downloaded to `vm/cache/` and pinned by
SHA-256. The VM shape matches ours, except that Alpine needs its initramfs to
load drivers. The test:

1. creates the VM in `vm_tmp/alpine-test` with a blank 64 MB disk and boots it
2. logs in as root on the serial console
3. checks that the kernel booted, the command line was passed, `/dev/vda` exists and `eth0` got a DHCP address
4. mounts the shared folder and checks that the guest reads a file written on the host, and writes one back
5. deletes the VM and its directory (keep them with `KEEP=1 make utm-test-alpine`)

A full run takes about 50 s. Alpine downloads its packages and kernel modules
at boot, so the Mac needs internet access.

## Troubleshooting

- **Alert "Internal error trying to connect to SPICE server".** QEMU exited
  during startup. UTM always talks to QEMU over SPICE, so this alert is the
  symptom, not the cause. The real error is printed by `utmctl start` /
  `make utm-start` as `QEMU error: …`.
- **See the exact QEMU command line** while the VM runs:
  ```bash
  ps -ww -o command= -p "$(pgrep -f QEMULauncher.app/Contents/MacOS/QEMULauncher)" | sed 's/ -\([a-zA-Z]\)/\n-\1/g'
  ```
- **`make utm-console` shows nothing.** Boot messages go out before you
  attach, and the console sends nothing on attach, so press Enter to get a
  new prompt.
- **"console … is already in use by PID …".** A serial console has a single
  input stream: with two readers attached, each byte goes to only one of
  them, and both show garbled text and seem to freeze. So `console` and
  `exec` take a lock and refuse while another process (another console, a
  running `exec`, `screen`, …) has the port open. Quit the other console
  with Ctrl-] or close its terminal, or pass `--force` to stop it and take
  over: `vm.sh console --force`.
- **`Error from event: … (OSStatus error -10004.)`** is printed by `utmctl`
  on every start although the start works; `vm/utm.sh start` filters it and
  checks the VM's status instead.
- **Serial scripting stalls.** BusyBox's shell asks the terminal for the
  cursor position (`ESC[6n`) and waits for the answer. `serial-exec.py`
  answers it; other tools may need to do the same.
- **"Claude/Terminal wants to access data from other apps".** This prompt
  appears if something tries to read UTM's private container
  (`~/Library/Containers/com.utmapp.UTM`). The runner never needs that, so
  declining is fine.
