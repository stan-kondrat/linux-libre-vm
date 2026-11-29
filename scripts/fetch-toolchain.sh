#!/usr/bin/env bash
# ═════════════════════════════════════════════════════════════════════════════
# Fetch the self-hosting toolchain sources (see docs/self-hosting.md):
#
#   - git submodules under sources/toolchain/ (binutils, gcc, glibc, bc, perl,
#     python, node, git),
#     shallow, by the release tag recorded in .gitmodules (`ref`), verified
#     against the commit pinned in the index. Fetching by tag avoids servers
#     that refuse to serve an arbitrary commit (which would otherwise force a
#     full-history clone — gcc is several GB).
#   - release tarballs (make, m4, bison, flex, zlib, bzip2, curl, less, patch, cpio, xz, zstd, libarchive, e2fsprogs) and the
#     dated Mozilla CA bundle (cacert-<date>.pem) into
#     sources/toolchain/dist/, verified by SHA-256;
#   - gcc's prerequisites (gmp, mpfr, mpc, isl): the versions gcc's
#     contrib/download_prerequisites names, verified by the SHA-512 sums gcc
#     ships, and unpacked next to the tarball (the dev image has no bzip2/xz,
#     so builds inside the VM use the unpacked trees). The m4 and bison .tar.xz
#     are unpacked the same way.
#
# Usage: scripts/fetch-toolchain.sh [sources/toolchain/<name>...]
#        (default: all toolchain submodules, then the tarballs)
# ═════════════════════════════════════════════════════════════════════════════
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

DIST=sources/toolchain/dist

# name  sha256  url...
TARBALLS=(
  "make-4.4.1.tar.gz  dd16fb1d67bfab79a72f5e8390735c49e3e8e70b4945a15ab1f81ddb78658fb3  https://ftpmirror.gnu.org/gnu/make/make-4.4.1.tar.gz https://ftp.gnu.org/gnu/make/make-4.4.1.tar.gz"
  "m4-1.4.21.tar.xz   f25c6ab51548a73a75558742fb031e0625d6485fe5f9155949d6486a2408ab66  https://ftpmirror.gnu.org/gnu/m4/m4-1.4.21.tar.xz https://ftp.gnu.org/gnu/m4/m4-1.4.21.tar.xz"
  "bison-3.8.2.tar.xz 9bba0214ccf7f1079c5d59210045227bcf619519840ebfa80cd3849cff5a5bf2  https://ftpmirror.gnu.org/gnu/bison/bison-3.8.2.tar.xz https://ftp.gnu.org/gnu/bison/bison-3.8.2.tar.xz"
  "flex-2.6.4.tar.gz  e87aae032bf07c26f85ac0ed3250998c37621d95f8bd748b31f15b33c45ee995  https://github.com/westes/flex/releases/download/v2.6.4/flex-2.6.4.tar.gz"
  "zlib-1.3.2.tar.gz  bb329a0a2cd0274d05519d61c667c062e06990d72e125ee2dfa8de64f0119d16  https://zlib.net/zlib-1.3.2.tar.gz https://github.com/madler/zlib/releases/download/v1.3.2/zlib-1.3.2.tar.gz"
  "bzip2-1.0.8.tar.gz ab5a03176ee106d3f0fa90e381da478ddae405918153cca248e682cd0c4a2269  https://sourceware.org/pub/bzip2/bzip2-1.0.8.tar.gz"
  "curl-8.23.0.tar.gz e3de77cfa6367083c776a26647fc9f633b538c06c3baa73d931a252ac8f72b49  https://curl.se/download/curl-8.23.0.tar.gz https://github.com/curl/curl/releases/download/curl-8_23_0/curl-8.23.0.tar.gz"
  "less-710.tar.gz    d1008fb78dcae1323ddab664bcb352a61f022b1b131bd8018548e021d975ec7a  https://www.greenwoodsoftware.com/less/less-710.tar.gz"
  "cacert-2026-11-05.pem 427c064216761a1e72a8b30f0d954d08cb6e4435a82091fb865afd20c8497285  https://curl.se/ca/cacert-2026-11-05.pem"
  "patch-2.8.1.tar.gz 0f7b43c7ea450c5d3e9eaf8301177628bc0171d580b2bd6a72822409767144ff  https://ftpmirror.gnu.org/gnu/patch/patch-2.8.1.tar.gz https://ftp.gnu.org/gnu/patch/patch-2.8.1.tar.gz"
  "cpio-2.15.tar.gz   efa50ef983137eefc0a02fdb51509d624b5e3295c980aa127ceee4183455499e  https://ftpmirror.gnu.org/gnu/cpio/cpio-2.15.tar.gz https://ftp.gnu.org/gnu/cpio/cpio-2.15.tar.gz"
  "xz-5.8.4.tar.gz    0014c7886930454fe8bd4228665b51af55eeae560ea135c9c4cd33f55b2591d9  https://github.com/tukaani-project/xz/releases/download/v5.8.4/xz-5.8.4.tar.gz"
  "zstd-1.6.0.tar.gz  2ba599ae2a257976278e7e71e998433a387bfd18aa7b78678229fd5d84f5e9b8  https://github.com/facebook/zstd/releases/download/v1.6.0/zstd-1.6.0.tar.gz"
  "libarchive-3.8.11.tar.gz 900fe9fc7237c2b04f090f3c3648de8fe597525771f5035016537ce2d667d12b  https://github.com/libarchive/libarchive/releases/download/v3.8.11/libarchive-3.8.11.tar.gz https://www.libarchive.org/downloads/libarchive-3.8.11.tar.gz"
  "e2fsprogs-1.47.4.tar.gz da274408bebbfd13a5a2fc3cfc66e3ffff17c48534673aa67f88d49b99123b96  https://mirrors.edge.kernel.org/pub/linux/kernel/people/tytso/e2fsprogs/v1.47.4/e2fsprogs-1.47.4.tar.gz https://www.kernel.org/pub/linux/kernel/people/tytso/e2fsprogs/v1.47.4/e2fsprogs-1.47.4.tar.gz"
)
# Archives also unpacked here (consumers without bzip2/xz use the directory)
UNPACK=(m4-1.4.21.tar.xz bison-3.8.2.tar.xz)

retry() {
  local i
  for i in 1 2 3; do
    "$@" && return 0
    echo "  attempt $i failed; retrying in $((i * 20))s" >&2
    sleep $((i * 20))
  done
  return 1
}

sha512() {
  if command -v sha512sum >/dev/null; then sha512sum "$1" | cut -d' ' -f1
  else shasum -a 512 "$1" | cut -d' ' -f1; fi
}

sha256() {
  if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

download() {
  if command -v curl >/dev/null; then curl -fsSL -o "$2" "$1"
  else wget -q -O "$2" "$1"; fi
}

# ── git sources ─────────────────────────────────────────────────────────────
if [ $# -gt 0 ]; then
  paths=("$@")
else
  paths=($(git config -f .gitmodules --get-regexp '\.path$' | awk '{ print $2 }' |
           grep '^sources/toolchain/'))
fi
for sm in "${paths[@]}"; do
  url=$(git config -f .gitmodules "submodule.$sm.url")
  ref=$(git config -f .gitmodules "submodule.$sm.ref")
  # Pinned commit: .gitmodules `commit` (always present) and the index gitlink
  # (present once the submodule is staged or committed) — they must agree
  pinned=$(git config -f .gitmodules "submodule.$sm.commit" || true)
  indexed=$(git ls-files -s -- "$sm" | awk '$1 == "160000" { print $2 }')
  if [ -n "$pinned" ] && [ -n "$indexed" ] && [ "$pinned" != "$indexed" ]; then
    echo "ERROR: $sm: .gitmodules pins $pinned but the index has $indexed" >&2; exit 1
  fi
  sha=${indexed:-$pinned}
  [ -n "$sha" ] || { echo "ERROR: $sm: no pinned commit (.gitmodules 'commit' or index)" >&2; exit 1; }

  if [ "$(git -C "$sm" rev-parse -q --verify HEAD 2>/dev/null)" = "$sha" ]; then
    echo "=== $sm: already at ${sha:0:12} (${ref#refs/tags/})"
    continue
  fi
  echo "=== $sm: fetching ${ref#refs/tags/} from $url"
  # Registers the URL; fails harmlessly for a submodule not yet in the index
  git submodule init -q -- "$sm" 2>/dev/null || true
  mkdir -p "$sm"
  git -C "$sm" rev-parse --git-dir >/dev/null 2>&1 &&
    [ "$(git -C "$sm" rev-parse --show-toplevel)" = "$(cd "$sm" && pwd -P)" ] ||
    git init -q "$sm"
  retry git -C "$sm" fetch -q --depth 1 "$url" "$ref"
  got=$(git -C "$sm" rev-parse 'FETCH_HEAD^{commit}')
  [ "$got" = "$sha" ] || {
    echo "ERROR: $ref is $got upstream, but $sm is pinned to $sha" >&2
    exit 1
  }
  git -C "$sm" checkout -q --detach "$sha"
done

# ── release tarballs ────────────────────────────────────────────────────────
mkdir -p "$DIST"
for entry in "${TARBALLS[@]}"; do
  read -r name want urls <<<"$entry"
  file=$DIST/$name
  if [ -f "$file" ] && [ "$(sha256 "$file")" = "$want" ]; then
    echo "=== $name: ok"
    continue
  fi
  ok=
  for url in $urls; do
    echo "=== $name: downloading $url"
    if retry download "$url" "$file.part" && [ "$(sha256 "$file.part")" = "$want" ]; then
      mv "$file.part" "$file"; ok=1; break
    fi
    echo "  checksum mismatch or download failed" >&2
  done
  rm -f "$file.part"
  [ -n "$ok" ] || { echo "ERROR: could not fetch $name with SHA-256 $want" >&2; exit 1; }
done

# ── gcc prerequisites (names and SHA-512 from the pinned gcc tree) ─────────
GCC=sources/toolchain/gcc
if [ -f "$GCC/contrib/download_prerequisites" ]; then
  base=$(sed -n "s/^base_url='\(.*\)'$/\1/p" "$GCC/contrib/download_prerequisites")
  base=${base/#http:/https:}
  for v in gmp mpfr mpc isl; do
    name=$(sed -n "s/^$v='\(.*\)'$/\1/p" "$GCC/contrib/download_prerequisites")
    want=$(awk -v n="$name" '$2 == n { print $1 }' "$GCC/contrib/prerequisites.sha512")
    [ -n "$name" ] && [ -n "$want" ] || { echo "ERROR: gcc prerequisite $v not found in $GCC/contrib" >&2; exit 1; }
    file=$DIST/$name
    if [ -f "$file" ] && [ "$(sha512 "$file")" = "$want" ]; then
      echo "=== $name: ok"
    else
      echo "=== $name: downloading $base$name"
      retry download "$base$name" "$file.part" &&
        [ "$(sha512 "$file.part")" = "$want" ] ||
        { rm -f "$file.part"; echo "ERROR: could not fetch $name with SHA-512 $want" >&2; exit 1; }
      mv "$file.part" "$file"
      rm -rf "$DIST/${name%.tar.*}"
    fi
    UNPACK+=("$name")
  done
else
  echo "=== gcc prerequisites: skipped ($GCC not fetched)"
fi

# ── unpacked copies ─────────────────────────────────────────────────────────
for name in "${UNPACK[@]}"; do
  dir=$DIST/${name%.tar.*}
  [ -d "$dir" ] && continue
  echo "=== $name: unpacking"
  rm -rf "$dir.part" && mkdir "$dir.part"
  tar -xf "$DIST/$name" -C "$dir.part"
  mv "$dir.part/${name%.tar.*}" "$dir" && rmdir "$dir.part"
done

echo "=== Toolchain sources ready"
