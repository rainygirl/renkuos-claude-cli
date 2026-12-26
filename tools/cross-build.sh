#!/bin/sh
# cross-build.sh - build package/ps-shim/ps-children.c for one architecture
# and leave dist/ps-children.<arch> (x86_64, arm64, or x86 for the 32-bit
# hybrid's gcc 13 side). Uses the RenkuOS build trees in local containers,
# as renkuos-roca's tools/cross-build.sh does:
#
#   tools/cross-build.sh arm64      haiku-builder
#   tools/cross-build.sh x86_64     haiku-chromium
#   tools/cross-build.sh x86        vaio-p-builder
#   tools/cross-build.sh all
#
#   ARM64_CONTAINER, ARM64_GENERATED, X64_CONTAINER, X64_SYSROOT, X64_CC,
#   X86_CONTAINER, X86_GENERATED   as in renkuos-roca
set -eu

ARM64_CONTAINER=${ARM64_CONTAINER:-haiku-builder}
ARM64_GENERATED=${ARM64_GENERATED:-/root/renku-arm64-work/generated.arm64}
X64_CONTAINER=${X64_CONTAINER:-haiku-chromium}
X64_SYSROOT=${X64_SYSROOT:-/root/sysroot-x64}
X64_CC=${X64_CC:-/root/gen-x64/cross-tools-x86_64/bin/x86_64-unknown-haiku-gcc}
X86_CONTAINER=${X86_CONTAINER:-vaio-p-builder}
X86_GENERATED=${X86_GENERATED:-/vaio-p/work/generated.x86_gcc2h}

here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
src=$here/package/ps-shim/ps-children.c
mkdir -p "$here/dist"

# build CONTAINER PREP "CC and flags": compile src inside the container,
# after the shell commands PREP (which may set up a sysroot in $W), and write
# the binary to stdout.
build() {
	docker exec -i "$1" sh -c "
		set -e
		W=/tmp/ps-children.\$\$; mkdir -p \$W; cd \$W
		cat > ps-children.c
		$2
		$3 -O2 -Wall -s -o ps-children ps-children.c >&2
		cat ps-children; cd /; rm -rf \$W" < "$src"
}

one() {
	out=$here/dist/ps-children.$1
	case $1 in
	arm64)
		G=$ARM64_GENERATED
		P=$G/objects/haiku/arm64/packaging/packages_build/minimum
		build "$ARM64_CONTAINER" "
			mkdir -p \$W/sysroot/boot/system
			ln -sfn $P/hpkg_-haiku_devel.hpkg/contents/develop \$W/sysroot/boot/system/develop
			SYSLIBS=\$(ls -d $G/build_packages/gcc_syslibs-*-arm64/lib | head -1)" \
			"$G/cross-tools-arm64/bin/aarch64-unknown-haiku-gcc --sysroot=\$W/sysroot \
			-L$P/hpkg_-haiku.hpkg/contents/lib -L\$SYSLIBS" > "$out" ;;
	x86_64)
		build "$X64_CONTAINER" : "$X64_CC --sysroot=$X64_SYSROOT \
			-L$X64_SYSROOT/boot/system/develop/lib -L$X64_SYSROOT/boot/system/lib" > "$out" ;;
	x86)
		G=$X86_GENERATED
		P=$G/objects/haiku/x86_gcc2/packaging/packages_build/regular
		build "$X86_CONTAINER" "
			S=\$W/sysroot/boot/system; mkdir -p \$S/develop/lib
			ln -sfn $P/hpkg_-haiku_devel.hpkg/contents/develop/headers \$S/develop/headers
			cp -a $P/hpkg_-haiku_x86_devel.hpkg/contents/develop/lib/x86 \$S/develop/lib/
			ln -sfn $P/hpkg_-haiku_x86.hpkg/contents/lib \$S/lib" \
			"$G/cross-tools-x86/bin/i586-pc-haiku-gcc --sysroot=\$W/sysroot \
			-I$P/hpkg_-haiku_x86_devel.hpkg/contents/develop/headers \
			-B\$S/develop/lib/x86/ -L\$S/develop/lib/x86 -L\$S/lib/x86" > "$out" ;;
	*) echo "usage: $0 arm64|x86_64|x86|all" >&2; exit 1 ;;
	esac
	chmod 0755 "$out"
	file "$out"
}

case ${1-} in
all) for a in x86_64 arm64 x86; do one $a; done ;;
*) one "${1-}" ;;
esac
