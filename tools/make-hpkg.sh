#!/bin/sh
# make-hpkg.sh - make dist/claude_code-<version>-any.hpkg, the launcher
# (package/claude) as a package, with its ps shim (package/ps-shim) and the
# shim's helper for every architecture: run tools/cross-build.sh all first. Claude Code itself is not in it: the
# launcher downloads it on the first run. The version is in package/VERSION.
#
# On RenkuOS/Haiku the system's package tool is used; anywhere else the Linux
# build of it in a RenkuOS build tree inside a local Docker container.
#
#   CONTAINER, GENERATED   for the Docker route (default haiku-builder,
#                          /root/renku-arm64-work/generated.arm64)
set -eu

CONTAINER=${CONTAINER:-haiku-builder}
GENERATED=${GENERATED:-/root/renku-arm64-work/generated.arm64}

here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
name=claude_code
version=$(cat "$here/package/VERSION")
plain=${version%-*}
grep -q "^version=$plain\$" "$here/package/claude" ||
	{ echo "error: package/claude and package/VERSION disagree" >&2; exit 1; }

stage=$here/dist/.stage
rm -rf "$stage"
# install.sh carries copies of the shim; they must not drift apart.
for pair in "PS_SHIM ps" "PS_CHILDREN_C ps-children.c"; do
	set -- $pair
	sed -n "/<<'$1'\$/,/^$1\$/p" "$here/install.sh" | sed '1d;$d' |
		cmp -s - "$here/package/ps-shim/$2" ||
		{ echo "error: install.sh's copy of package/ps-shim/$2 differs" >&2; exit 1; }
done
for arch in x86_64 arm64 x86; do
	[ -f "$here/dist/ps-children.$arch" ] ||
		{ echo "error: no dist/ps-children.$arch: run tools/cross-build.sh all" >&2; exit 1; }
done
mkdir -p "$stage/bin" "$stage/lib/$name" "$stage/documentation/packages/$name"
install -m 0755 "$here/package/claude" "$stage/bin/claude"
install -m 0755 "$here/package/ps-shim/ps" "$stage/lib/$name/ps"
for arch in x86_64 arm64 x86; do
	install -m 0755 "$here/dist/ps-children.$arch" "$stage/lib/$name/ps-children.$arch"
done
install -m 0644 "$here"/README*.md "$here/LICENSE" \
	"$stage/documentation/packages/$name/"

cat > "$stage/.PackageInfo" <<INFO
name		$name
version		$version
architecture	any
summary		"Claude Code in the terminal (unofficial launcher)"
description	"Runs Claude Code $plain, the last release that is plain JavaScript, on the packaged Node.js. Claude Code is Anthropic's software and is not in this package: the first run of claude downloads the unmodified release from npm, checks it and unpacks it to ~/config/non-packaged/lib/claude-code. Start it with claude in a Terminal; it asks you to log in. Not affiliated with or supported by Anthropic."
packager	"RENKU <renku@localhost>"
vendor		"RENKU"
copyrights {
	"2026 Lee JunHaeng"
}
licenses {
	"MIT"
}
urls {
	"https://github.com/rainygirl/renkuos-claude-cli"
}
provides {
	$name = $plain
	cmd:claude = $plain
}
requires {
	haiku
	cmd:node
	cmd:rg
}
INFO

out=$here/dist/$name-$version-any.hpkg
rm -f "$out"
if [ "$(uname -s)" = Haiku ]; then
	(cd "$stage" && package create -q -z zlib "$out")
	package list "$out"
else
	remote=/tmp/claude-hpkg.$$
	docker exec "$CONTAINER" mkdir -p "$remote/root" "$remote/lib"
	COPYFILE_DISABLE=1 tar --no-xattrs --no-mac-metadata -cf - -C "$stage" . |
		docker exec -i "$CONTAINER" tar xf - --no-same-owner -C "$remote/root"
	# The Linux build of `package` keeps file attributes in its build tree,
	# by inode, also those of deleted files: a reused inode would bring a
	# stranger's attributes into the package. So it runs with a copy of its
	# libraries that points to an empty directory, at a path of the same length.
	docker exec -i "$CONTAINER" sh -s "$GENERATED" "$remote" <<'EOS'
set -e
cp "$1"/objects/linux/lib/*.so "$2/lib/"
old=$(grep -ao '/[[:alnum:]/._-]*/attributes' "$2/lib/libroot_build.so" | head -1)
new="$2/a"; while [ ${#new} -lt ${#old} ]; do new="${new}a"; done
[ -n "$old" ] && [ ${#new} -eq ${#old} ] || { echo "cannot redirect $old" >&2; exit 1; }
OLD=$old NEW=$new perl -0777 -pi -e 's/\Q$ENV{OLD}\E\0/$ENV{NEW}\0/' "$2/lib/libroot_build.so"
grep -q "$new" "$2/lib/libroot_build.so"
mkdir "$new"
export LD_LIBRARY_PATH="$2/lib"
P=$1/objects/linux/arm64/release/tools/package/package
cd "$2/root"
$P create -q -z zlib ../pkg.hpkg
$P list ../pkg.hpkg
EOS
	docker cp -q "$CONTAINER:$remote/pkg.hpkg" "$out"
	docker exec "$CONTAINER" rm -rf "$remote"
fi
rm -rf "$stage"
echo "$out"
