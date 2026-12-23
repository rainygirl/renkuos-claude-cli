#!/bin/sh
# build-native.sh - build ripgrep on RenkuOS arm64 itself.
#
#   sh build-native.sh ripgrep-<ver>-vendored.tgz [OUTDIR]
#
# Needs rust_bin (rustc/cargo 1.90.0 for aarch64-unknown-haiku) from
# https://pkgman.rainygirl.com/arm64; it pulls in gcc and haiku_devel for
# the link. On an image whose /boot is the live ISO's ~450 MiB, install it
# into the home location: pkgman install -H rust_bin.
#
# No network: the tarball from fetch-source.sh carries every crate. Leaves
# OUTDIR/rg (stripped release build, default features) and OUTDIR/rg.1
# (man page from `rg --generate man`). Default OUTDIR: ./ripgrep-out.
set -eu

src=${1:?usage: sh build-native.sh ripgrep-<ver>-vendored.tgz [OUTDIR]}
out=${2:-$(pwd)/ripgrep-out}
[ "$(uname -s)" = Haiku ] && [ "$(getarch)" = arm64 ] ||
	{ echo "error: run this on RenkuOS arm64" >&2; exit 1; }
command -v cargo >/dev/null || { echo "error: no cargo (pkgman install rust_bin)" >&2; exit 1; }

work=$(mktemp -d /tmp/rg-build.XXXXXX)
tar xzf "$src" -C "$work"
cd "$work"/ripgrep-*
CARGO_PROFILE_RELEASE_DEBUG=0 CARGO_PROFILE_RELEASE_STRIP=symbols \
	cargo build --release --offline --locked
mkdir -p "$out"
cp target/release/rg "$out/rg"
"$out/rg" --generate man > "$out/rg.1"
cp COPYING LICENSE-MIT UNLICENSE "$out/"
cd / && rm -rf "$work"
"$out/rg" --version
echo "$out"
