#!/bin/sh
# make-hpkg.sh - package the ripgrep that build-native.sh left.
#
#   ripgrep-arm64/make-hpkg.sh BUILDDIR [version-revision]
#
# BUILDDIR holds rg, rg.1 and the three license files (build-native.sh's
# output, copied off the guest). Writes dist/ripgrep-<version>-arm64.hpkg.
# The version defaults to 14.1.1-1. On RenkuOS/Haiku the system's package
# tool is used; anywhere else the Linux build of it in the arm64 RenkuOS
# build tree inside a local Docker container, run as R Memo's make-hpkg.sh
# does: with a private attribute database, so the package carries no file
# attributes.
#
#   ARM64_CONTAINER, ARM64_GENERATED   for the Docker route (default
#              haiku-builder, /root/renku-arm64-work/generated.arm64)
set -eu

ARM64_CONTAINER=${ARM64_CONTAINER:-haiku-builder}
ARM64_GENERATED=${ARM64_GENERATED:-/root/renku-arm64-work/generated.arm64}

die() { echo "error: $*" >&2; exit 1; }

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
build=${1:?usage: $0 BUILDDIR [version-revision]}
version=${2:-14.1.1-1}
case $version in *-*) ;; *) die "the version needs a revision, as in 14.1.1-1" ;; esac
plain=${version%-*}
for f in rg rg.1 COPYING LICENSE-MIT UNLICENSE; do
	[ -f "$build/$f" ] || die "missing $build/$f"
done

if [ "$(uname -s)" = Haiku ]; then
	native=1
else
	native=0
	docker exec "$ARM64_CONTAINER" true 2>/dev/null \
		|| die "not on RenkuOS/Haiku, and container $ARM64_CONTAINER is not running"
fi

mkdir -p "$here/dist"
stage=$here/dist/.stage
rm -rf "$stage"
# MIT is one of the system's licenses; the Unlicense is not, so the package
# carries its text under data/licenses, as package create requires.
mkdir -p "$stage/bin" "$stage/documentation/man/man1" \
	"$stage/documentation/packages/ripgrep" "$stage/data/licenses"
install -m 0644 "$build/UNLICENSE" "$stage/data/licenses/Unlicense"
install -m 0755 "$build/rg" "$stage/bin/rg"
install -m 0644 "$build/rg.1" "$stage/documentation/man/man1/rg.1"
for f in COPYING LICENSE-MIT UNLICENSE; do
	install -m 0644 "$build/$f" "$stage/documentation/packages/ripgrep/$f"
done

cat > "$stage/.PackageInfo" <<INFO
name		ripgrep
version		$version
architecture	arm64
summary		"A search tool that combines the usability of ag with the speed of grep"
description	"ripgrep is a line-oriented search tool that recursively searches the current directory for a regex pattern, respecting gitignore rules. Built natively on RenkuOS arm64 with rust_bin 1.90.0, default features."
packager	"RENKU <renku@localhost>"
vendor		"RENKU"
copyrights {
	"2015-2024 Andrew Gallant"
}
licenses {
	"MIT"
	"Unlicense"
}
urls {
	"https://github.com/BurntSushi/ripgrep"
}
source-urls {
	"https://github.com/BurntSushi/ripgrep/archive/refs/tags/$plain.tar.gz"
}
provides {
	ripgrep = $plain
	cmd:rg = $plain
}
requires {
	haiku
	lib:libgcc_s
}
INFO

out=$here/dist/ripgrep-$version-arm64.hpkg
rm -f "$out"
if [ $native = 1 ]; then
	(cd "$stage" && package create -q "$out")
	package list "$out"
else
	remote=/tmp/rg-hpkg.$$
	docker exec "$ARM64_CONTAINER" mkdir -p "$remote/root"
	COPYFILE_DISABLE=1 tar --no-xattrs --no-mac-metadata -cf - -C "$stage" . \
		| docker exec -i "$ARM64_CONTAINER" tar xf - --no-same-owner -C "$remote/root"
	docker exec -i "$ARM64_CONTAINER" sh -s "$ARM64_GENERATED/objects/linux/lib" "$remote" <<'EOS'
set -e
mkdir -p "$2/lib" && cp "$1"/*.so "$2/lib/"
old=$(grep -ao '/[[:alnum:]/._-]*/attributes' "$2/lib/libroot_build.so" | head -1)
new="$2/a"; while [ ${#new} -lt ${#old} ]; do new="${new}a"; done
[ -n "$old" ] && [ ${#new} -eq ${#old} ] || { echo "cannot redirect $old" >&2; exit 1; }
OLD=$old NEW=$new perl -0777 -pi -e 's/\Q$ENV{OLD}\E\0/$ENV{NEW}\0/' "$2/lib/libroot_build.so"
grep -q "$new" "$2/lib/libroot_build.so" && mkdir "$new"
EOS
	docker exec "$ARM64_CONTAINER" sh -c "
		set -e
		export LD_LIBRARY_PATH='$remote/lib'
		P=$ARM64_GENERATED/objects/linux/arm64/release/tools/package/package
		cd '$remote/root' && \$P create -q -z zlib ../pkg.hpkg && \$P list ../pkg.hpkg
		if \$P list -a ../pkg.hpkg | grep -q '^ *<'; then
			echo 'the package has file attributes:' >&2
			\$P list -a ../pkg.hpkg | grep -B1 '^ *<' >&2; exit 1
		fi"
	docker cp "$ARM64_CONTAINER:$remote/pkg.hpkg" "$out"
	docker exec "$ARM64_CONTAINER" rm -rf "$remote"
fi
rm -rf "$stage"
echo "$out"
