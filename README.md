# Super Minimal Linux Libre

Build a stripped-down GNU/Linux system from scratch using Linux-libre kernel, GNU coreutils, glibc, and GCC — no non-free firmware, minimal footprint, minimal attack surface.

**Status:** Both x86_64 and arm64 boot to shell with DHCP networking ✅

**Target:** x86_64 (amd64, QEMU q35 + virtio-pci), arm64 (aarch64, QEMU virt + virtio-pci).

**Build host:** x86_64 or aarch64 Linux — auto-detected

---

## Quick Start

```bash
# Prerequisites: cross-compiler, build tools, QEMU
# On x86_64 host: xbps-install -S cross-aarch64-linux-gnu cross-aarch64-linux-gnu-libc
# (or equivalent for your distro)

scripts/fetch-submodules.sh    # shallow, pinned commits only

# Full build + boot
make build              # all userland + kernel, both arches
make install            # install to rootfs/
make disk-image         # create ext4 images (no root needed)
make qemu-x86_64        # boot x86_64 in QEMU (Ctrl-C to exit)
make qemu-arm64         # boot arm64 in QEMU (Ctrl-C to exit)
```

To just run it, nothing has to be built: the VM targets download the latest
[release](https://github.com/stan-kondrat/linux-libre-vm/releases) by default
(`VM_SOURCE=local` uses your own build, `VM_RELEASE=edge` the newest build of
`main`). On an Apple Silicon Mac, the arm64
image runs in UTM with hardware virtualization:
`make utm-create utm-start utm-console`. See [docs/utm.md](docs/utm.md).
With plain QEMU on any host (including inside a Linux build VM):
`make qemu-start qemu-console`. See [docs/qemu.md](docs/qemu.md).

### Dev image

A second, larger image with a toolchain built from the same pinned sources
(gcc, binutils, glibc, make, perl, Python, Node.js), git, less, curl and a
full OpenSSL with a CA bundle (so `git clone` works over HTTPS), the image tools
`patch`, `cpio`, `xz`, `zstd` and `e2fsprogs` (`mke2fs -d` from a tarball), and cross compilers for
seven targets under `/opt/cross`. Like the base image, it is built once and
then used as it is: a build runtime for other projects, not a system that
rebuilds itself.

- [docs/self-hosting.md](docs/self-hosting.md): the native toolchain and the dev image
- [docs/cross-toolchains.md](docs/cross-toolchains.md): the cross toolchains
- [docs/ci-dev.md](docs/ci-dev.md): building and publishing both in GitHub CI
  (each commit on `main` is built once; its tag publishes that build)

The dev image is also a container image, so a CI job can build inside it:

```yaml
runs-on: ubuntu-24.04            # or ubuntu-24.04-arm
container: ghcr.io/stan-kondrat/linux-libre-vm-dev:v0.4.0
```

`/usr/share/linux-libre-vm/release` (and `/etc/os-release`) in the container and in
the disk image say which release it is. See [docs/ci-dev.md](docs/ci-dev.md#container-image).

---

## Git Submodules

All third-party sources are managed as git submodules under `sources/` — **never modified directly**.

### Submodule URLs

| Package | Repository | Version | Notes |
|---------|-----------|---------|-------|
| linux-libre | `git://linux-libre.fsfla.org/releases.git` | `v7.1.3-gnu` | deblobbed kernel |
| bash | `https://git.savannah.gnu.org/git/bash.git` | `bash-5.3` | GNU bash shell |
| coreutils | `https://git.savannah.gnu.org/git/coreutils.git` | `v9.6` | GNU coreutils |
| grep | `https://git.savannah.gnu.org/git/grep.git` | `v3.11` | GNU grep |
| sed | `https://git.savannah.gnu.org/git/sed.git` | `v4.9` | GNU sed |
| gawk | `https://git.savannah.gnu.org/git/gawk.git` | `gawk-5.4.1` | GNU awk |
| findutils | `https://git.savannah.gnu.org/git/findutils.git` | `v4.10.0` | GNU findutils |
| diffutils | `https://git.savannah.gnu.org/git/diffutils.git` | `v3.10` | GNU diffutils |
| gzip | `https://git.savannah.gnu.org/git/gzip.git` | `v1.13` | GNU gzip |
| tar | `https://git.savannah.gnu.org/git/tar.git` | `v1.35` | GNU tar |
| vim | `https://github.com/vim/vim.git` | `v9.2.0725` | vim editor |
| iproute2 | `https://git.kernel.org/pub/scm/network/iproute2/iproute2.git` | `v7.1.0` | network tools |
| procps-ng | `https://gitlab.com/procps-ng/procps.git` | `v4.0.5` | procps tools |
| util-linux | `https://git.kernel.org/pub/scm/utils/util-linux/util-linux.git` | `v2.40.4` | system utilities |
| runit | `https://github.com/g-pape/runit/` | `v2.3.1` | init system |
| dhcpcd | `https://github.com/NetworkConfiguration/dhcpcd.git` | `v10.3.2` | DHCP client |
| ncurses | `https://github.com/ThomasDickey/ncurses-snapshots.git` | `v6_6` | terminal library (bash, vim, procps-ng, util-linux) |
| libxcrypt | `https://github.com/besser82/libxcrypt.git` | `v4.5.2` | libcrypt (`crypt()`) for sshd's password logins |
| openssl | `https://github.com/openssl/openssl.git` | `openssl-3.6.5` | libcrypto for OpenSSH |
| openssh | `https://github.com/openssh/openssh-portable.git` | `V_10_6_P1` | ssh server + client |

Dev image only (built by `mk/14-toolchain.mk`, see [docs/self-hosting.md](docs/self-hosting.md)):

| Package | Source | Version | Notes |
|---------|--------|---------|-------|
| git | `https://github.com/git/git.git` (`sources/toolchain/git`) | `v2.56.1` | `git clone` over HTTPS |
| curl | `https://curl.se/download/curl-8.23.0.tar.gz` (SHA-256 pinned) | `8.23.0` | libcurl with OpenSSL, for git |
| less | `https://www.greenwoodsoftware.com/less/less-710.tar.gz` (SHA-256 pinned) | `710` | pager |
| CA bundle | `https://curl.se/ca/cacert-2026-11-05.pem` (SHA-256 pinned) | `2026-11-05` | `/etc/ssl/certs/ca-certificates.crt` |
| patch | `https://ftp.gnu.org/gnu/patch/patch-2.8.1.tar.gz` (SHA-256 pinned) | `2.8.1` | applying patches |
| cpio | `https://ftp.gnu.org/gnu/cpio/cpio-2.15.tar.gz` (SHA-256 pinned) | `2.15` | cpio archives |
| xz | `https://github.com/tukaani-project/xz/releases/download/v5.8.4/xz-5.8.4.tar.gz` (SHA-256 pinned) | `5.8.4` | xz compression |
| zstd | `https://github.com/facebook/zstd/releases/download/v1.6.0/zstd-1.6.0.tar.gz` (SHA-256 pinned) | `1.6.0` | zstd compression |
| libarchive | `https://github.com/libarchive/libarchive/releases/download/v3.8.11/libarchive-3.8.11.tar.gz` (SHA-256 pinned) | `3.8.11` | tarball reading for `mke2fs -d` |
| e2fsprogs | `https://mirrors.edge.kernel.org/pub/linux/kernel/people/tytso/e2fsprogs/v1.47.4/e2fsprogs-1.47.4.tar.gz` (SHA-256 pinned) | `1.47.4` | ext4 images (`mke2fs`, `e2fsck`, `debugfs`) |

The dev image also builds the full OpenSSL (libssl, `openssl` tool, headers) from the same
`sources/openssl` pin as the base image's libcrypto.

GCC, glibc, and binutils are host-provided (sources included for reference only).

---

## File Structure

```
linux-libre-vm/
├── Makefile                      main entry — includes mk/*.mk
├── mk/                           modular Makefile fragments
│   ├── 00-vars.mk               variables, directories, flags
│   ├── 01-setup.mk              phony targets, build-dirs, check-env
│   ├── 02-fake-bin.mk           stub scripts for missing host tools
│   ├── 03-source-prep.mk        copy + patch pipeline
│   ├── 04-build-rules.mk        per-package build rule macros
│   ├── 05-packages.mk           package declarations, install, libs
│   ├── 07-kernel.mk             Linux-libre kernel (x86_64 + arm64)
│   ├── 08-clean-help.mk         clean, distclean, help
│   ├── 09-init.mk               init system + /etc skeleton
│   ├── 10-disk.mk               disk image + QEMU boot targets
│   ├── 11-test.mk               test targets
│   ├── 12-utm.mk                UTM runner (macOS)
│   ├── 13-qemu.mk               QEMU runner
│   ├── 14-toolchain.mk          native toolchain + dev image
│   ├── 15-cross-toolchain.mk    cross toolchains
│   ├── copy-libs.sh             copy shared libraries into a rootfs
│   ├── mkimage.sh               ext4 disk image from a rootfs (no root needed)
│   └── tee-log.sh               LOG=1 tee wrapper
│
├── scripts/
│   ├── fetch-submodules.sh      shallow, pinned submodule fetch
│   ├── fetch-toolchain.sh       toolchain sources + pinned tarballs
│   ├── release-manifest.sh      release manifest (versions, libraries, files)
│   ├── release-notes.sh         GitHub release notes (CI)
│   └── smoke-test.sh            boot an image, check console, DHCP, ssh key/password login (make test, CI)
│
├── sources/                      git submodules (NEVER modified)
│   └── <pkg>/                    per-package source trees
│
├── sources-patched/              patched source trees (gitignored)
├── sources-build/                per-arch build output (gitignored)
│   ├── x86_64/<pkg>/            x86_64 build directories
│   └── arm64/<pkg>/             arm64 build directories
│
├── sources-patches/              per-package patch files
├── build/                        shared build infrastructure (gitignored)
├── rootfs/                       staging root filesystems (gitignored)
│   ├── x86_64/                  x86_64 root (67M)
│   └── arm64/                   arm64 root (62M)
├── disks/                        bootable disk images (gitignored)
│   ├── disk-x86_64.img          x86_64 disk image (84M)
│   └── disk-arm64.img           arm64 disk image (72M)
├── build-logs/                   per-target build logs (gitignored)
│
├── kernel-x86_64.config         x86_64 kernel config (super minimal, PCI)
├── kernel-arm64.config          arm64 kernel config (super minimal)
│
├── templates/                    init system template files (tracked in git)
│   ├── etc/                     /etc skeleton
│   │   ├── fstab, passwd, group, shadow, hostname, hosts, resolv.conf
│   │   ├── ld.so.conf, ssh/sshd_config
│   │   ├── runit/{1,2,3,ctrlaltdel}
│   │   └── service/             getty, dhcpcd, sshd (runit services)
│   └── bin/                     poweroff, reboot, halt, shutdown, console-shell
│
└── README.md                    this file
```

---

## Build System

The Makefile orchestrates all builds through modular fragments under `mk/`.

### Prerequisites

| Package | Purpose |
|---------|---------|
| make | Build system driver |
| gcc | Host native compiler |
| autoconf / automake | Regenerating configure scripts |
| libtool, libltdl-dev (Debian) / libltdl-devel (Void) | `libtoolize`; `ltdl.m4` (libxcrypt's `LT_SYS_SYMBOL_USCORE`) |
| perl | libxcrypt's generated headers and symbol map |
| gettext | i18n framework (gnulib bootstrap) |
| texinfo | `makeinfo` for documentation |
| patch | Applying source patches |
| xz | Compression (gnulib bootstrap) |
| rsync | Copying source trees |
| bc | Kernel build (`timeconst.h`) |
| elfutils-devel | `libelf` headers (kernel objtool) |
| qemu-system-x86_64 / qemu-system-aarch64 | VM testing |

**Cross-compiler** (depending on host arch):

| Host | Install |
|------|---------|
| x86_64 | `gcc-aarch64-linux-gnu`, `linux-libc-dev-arm64-cross` (Debian) |
| aarch64 | `gcc-x86-64-linux-gnu` (Debian) |

### Usage

```bash
make help                          # all targets

# Build
make build                         # all userland + kernel, both targets
make bash                          # one package, both targets
make ARCH=x86_64 build-coreutils   # one package, one arch
make kernel                        # both kernels

# Install to rootfs
make install                       # everything
make ARCH=x86_64 install           # one arch

# Disk image (ext4 via mke2fs -d — no root/guestfish needed)
make disk-image                    # both arches
make disk-image-x86_64

# QEMU boot
make qemu-x86_64                   # boots to bash shell (QEMU q35 + virtio-pci)
make qemu-arm64                    # boots to bash shell (QEMU virt + virtio-pci)

# Tests
make test                          # boot each image: console, DHCP, ssh key + password login
make test-x86_64                   # one arch (scripts/smoke-test.sh)

# Logging
make build LOG=1                   # → build-logs/build.log

# Stripping
make STRIP=0 install               # skip binary stripping
```

### Build Pipeline

```
sources/<pkg>  ──copy+patch──→  sources-patched/<pkg>/  (once)
                                       │
                                ┌──────┴──────┐
                                ▼              ▼
                    sources-build/x86_64/   sources-build/arm64/
```

`make install` then copies built binaries to `rootfs/<arch>/`, runs strip, consolidates all binaries to `/bin`, copies required shared libraries, and creates `/etc` skeleton from templates.

### Auto-detection

- **On x86_64 host:** x86_64 = native `gcc`, arm64 = `aarch64-linux-gnu-` cross
- **On aarch64 host:** arm64 = native `gcc`, x86_64 = `x86_64-linux-gnu-` cross

### Packages (19 userland + 1 kernel)

ncurses coreutils bash grep sed gawk findutils diffutils gzip tar vim iproute2 procps-ng util-linux runit dhcpcd libxcrypt openssl openssh

The list is `USERLAND_PKGS` in `mk/00-vars.mk`. Optional features are set
explicitly per package there (`<pkg>_CONFIGURE`): without that, configure
enables whatever libraries the build host happens to have (OpenSSL, GMP, PAM,
readline, PCRE2, libelf, libcrypt, zlib ...), and native and cross builds
produce different images. The libraries the image does need come from pinned
sources: OpenSSL's libcrypto, libxcrypt's libcrypt.so.2 (strong hashes:
yescrypt, SHA-512, bcrypt ..., plus glibc's SHA-256, MD5, DES; no obsolete
API) and ncurses (libncursesw, with built-in descriptions for the usual
terminals; `/usr/share/terminfo` is read when present). From the build host
only glibc remains. Per-arch facts (serial console, kernel image, dynamic linker)
are one table there too; the build, install, kernel, init and QEMU rules are
macros over it.

### SSH

Both images run an OpenSSH server (OpenSSL's libcrypto and libxcrypt's
libcrypt built from the pinned sources, nothing from the build host): root,
key login only. Password logins work for users with a hash in `/etc/shadow`
(`$y$`, `$6$` ...) once `PasswordAuthentication yes` is set for them;
images built on this one, like linux-devbox-vm, do that for their user. The published
image contains no passwords and no keys: root has no password (`*`; the
serial console logs in without one), and host keys are created on each VM's
first boot. To log in over ssh, add your key on the serial console first:

```bash
mkdir -p /root/.ssh && chmod 700 /root/.ssh
echo 'ssh-rsa AAAA... you@host' >> /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys
```

Then connect. QEMU's user-mode network is not reachable from the host:
`SSH_PORT` makes `vm/qemu.sh` forward that host port (on 127.0.0.1) to the
guest's port 22. UTM's shared network is: use the guest's address (`ip addr`
on the console).

```bash
SSH_PORT=2222 make qemu-start && ssh -p 2222 root@127.0.0.1   # QEMU
ssh root@<guest address>                                      # UTM
```

The disk image script makes every file owned by root (`mk/mkimage.sh`):
`mke2fs -d` keeps the build user as owner, and sshd refuses keys under a
`/root` it does not own.

### Patches

Patches live in `sources-patches/<pkg>/` and apply once during copy to `sources-patched/`.

| Package | Patch | Reason |
|---------|-------|--------|
| gzip | rename `head` → `gzip_head` | Collides with aarch64 `sigcontext.h` |
| tar | remove `po` from SUBDIRS | No gettext needed |
| util-linux | remove `po` from SUBDIRS | No gettext needed |
| procps-ng | `echo -e` → `printf` in Makefile.am | POSIX sh compatibility |

---

## Verification

`make test` and CI boot each image under QEMU and check it with
`scripts/smoke-test.sh`: Linux-libre kernel, writable root filesystem, DHCP
address, an ssh login as root with a key added on the serial console, and an
ssh password login as a test user with a SHA-512 (`$6$`) password, also set
up on the console (`make test-dev` also checks the dev image's compilers, Python, Node.js, git, less and an HTTPS `git ls-remote`).
`make qemu-<arch> BOOT_DIAG=1` prints boot diagnostics (memory, processes,
network) from runit stage 1.

### Hardening

| Item | Status |
|------|--------|
| Setuid binaries | ✅ None (no shadow/sudo/PAM; login, su, chfn, chsh, runuser not built) |
| SSH | ✅ Key login only, no passwords; no keys in the image (added on the serial console) |
| Compiler hardening | ✅ `-fstack-protector-strong -D_FORTIFY_SOURCE=2`, full RELRO |
| File ownership | ✅ Every file in the image owned by root (`mk/mkimage.sh`) |
| /proc mount | ✅ `nosuid,noexec,nodev` |
| Seccomp | ✅ Built into both kernels (`CONFIG_SECCOMP_FILTER=y`) |
| Non-free blobs | 0 ✅ |

---

## Targets

| Metric | Target | Current |
|--------|--------|---------|
| Kernel image | < 3 MB | x86_64: 2.6M, arm64: 2.9M ✅ |
| Rootfs (uncompressed) | < 50 MB | x86_64: 46M ✅, arm64: 52M |
| RAM at idle | < 64 MB | x86_64: ~21M, arm64: ~14M ✅ |
| User-space processes | ≤ 15 | 15 ✅ (runit, runsvdir, 3 runsv, 2 svlogd, 5 dhcpcd with privilege separation, console bash, sshd) |
| Non-free blobs | 0 | 0 ✅ |

---

## Architecture

- Kernel: Linux-libre → directly booted by QEMU (`-kernel bzImage` / `-kernel Image.gz`)
- x86_64 machine: QEMU q35 with virtio-pci (block + network), no ACPI
- arm64 machine: QEMU virt with virtio-mmio (block) + virtio-pci (network)
- Init: runit (statically linked) → PID 1
- Services: getty on serial console (ttyS0 / ttyAMA0), dhcpcd, sshd
- Rootfs: ext4 image, created via `mke2fs -d` + `debugfs` (no loop devices, no root),
  all files owned by root, fixed timestamps/UUID (`SOURCE_DATE_EPOCH`)
- Boot: QEMU + kernel + raw disk image, no bootloader needed
- Networking: QEMU slirp user-mode, dhcpcd
- Library path: `/usr/lib64 → /lib` for ld-linux compatibility
