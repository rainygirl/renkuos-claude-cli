#!/bin/sh
# fetch-source.sh - ripgrep's source with every crate vendored, for an
# offline build on RenkuOS arm64.
#
#   ripgrep-arm64/fetch-source.sh [OUTDIR]
#
# Runs on any machine with curl and cargo (not on the guest). Downloads the
# pinned release tarball, checks its SHA-256, runs `cargo vendor --locked`
# and writes OUTDIR/ripgrep-<ver>-vendored.tgz (default OUTDIR: dist/).
# Copy that to the guest and run build-native.sh there.
set -eu

RG_VERSION=14.1.1
RG_SHA256=4dad02a2f9c8c3c8d89434e47337aa654cb0e2aa50e806589132f186bf5c2b66

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
out=${1:-$here/dist}
mkdir -p "$out"
out=$(cd "$out" && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/rg-src.XXXXXX")
trap 'rm -rf "$tmp"' EXIT INT TERM

cd "$tmp"
curl -fsSL -o rg.tgz "https://github.com/BurntSushi/ripgrep/archive/refs/tags/$RG_VERSION.tar.gz"
sum=$(shasum -a 256 rg.tgz 2>/dev/null || sha256sum rg.tgz)
[ "${sum%% *}" = "$RG_SHA256" ] || { echo "error: SHA-256 mismatch: ${sum%% *}" >&2; exit 1; }
tar xzf rg.tgz
cd "ripgrep-$RG_VERSION"
mkdir -p .cargo
cargo vendor --locked vendor > .cargo/config.toml
cd ..
COPYFILE_DISABLE=1 tar --no-xattrs -czf "$out/ripgrep-$RG_VERSION-vendored.tgz" "ripgrep-$RG_VERSION" 2>/dev/null ||
	tar -czf "$out/ripgrep-$RG_VERSION-vendored.tgz" "ripgrep-$RG_VERSION"
echo "$out/ripgrep-$RG_VERSION-vendored.tgz"
