#!/bin/sh
# install.sh - install Claude Code on RenkuOS (and Haiku): x86_gcc2, x86_64
# or arm64.
#
# Anthropic ships Claude Code as one native binary, compiled with Bun, for
# darwin and linux on x64/arm64. There is no Haiku build and no 32-bit build,
# so https://claude.ai/install.sh has nothing to give this machine. Nor can
# the JavaScript be taken out of that binary: in current releases it is
# compiled ahead of time to Linux x86-64 machine code, with no source left in.
#
# What works instead: Claude Code was a plain Node.js bundle up to and
# including v2.1.112, and there is a packaged Node for every architecture
# here: Node 20 from HaikuPorts on x86_gcc2 and x86_64, Node 24 (nodejs_bin)
# from https://pkgman.rainygirl.com/arm64 on arm64. So this installs that
# last pure-JS release and runs it on the packaged Node. Nothing is compiled and
# nothing is patched - it is the unmodified npm tarball.
#
# What it puts where:
#
#   pkgman                                  nodejs20[_x86], ripgrep[_x86];
#                                           arm64: nodejs_bin, ripgrep
#   ~/config/non-packaged/lib/claude-code   the cli.js bundle from npm
#   ~/config/non-packaged/bin/claude        launcher (already on the default PATH)
#   ~/config/non-packaged/lib/claude_code   a ps shim, first on the launcher's
#                                           PATH, and its helper, built here
#                                           if there is a C compiler
#
# Two environment variables the launcher sets, both load-bearing:
#
#   USE_BUILTIN_RIPGREP=0   the npm package vendors ripgrep for linux/darwin
#                           only, so point Claude Code at the pkgman one.
#   DISABLE_AUTOUPDATER=1   without it Claude Code updates itself to 2.1.113
#                           or later, which is the native-binary wrapper, and
#                           then nothing runs at all.
#
# Usage:
#   ./install.sh
#   ./install.sh --uninstall
#
# Options:
#   --version VER   Claude Code version (default: 2.1.112). Later releases are
#                   native-only and cannot run here.
#   --prefix DIR    install root (default: ~/config/non-packaged)
#   --no-pkgman     never call pkgman; fail if node or ripgrep is missing
#   --heap MB       V8 old-space limit for the launcher. Default on x86_gcc2:
#                   40% of RAM, capped at 1024. On x86_64 and arm64: 0.
#                   0 leaves Node's own default alone.
#   --force         install even if the version asked for looks native-only
#   --uninstall     remove the launcher and the bundle (leaves pkgman packages)
set -eu

CC_VERSION=2.1.112
LAST_JS_VERSION=2.1.112
REGISTRY=${REGISTRY:-https://registry.npmjs.org}
HEAP_CAP_MB=1024
HEAP_SHARE=40

prefix=$HOME/config/non-packaged
use_pkgman=1
force=0
uninstall=0
heap=

die() { echo "error: $*" >&2; exit 1; }
note() { echo "==> $*"; }

while [ $# -gt 0 ]; do
	case $1 in
		--version) [ $# -ge 2 ] || die "--version needs a version"; CC_VERSION=$2; shift 2 ;;
		--prefix) [ $# -ge 2 ] || die "--prefix needs a directory"; prefix=$2; shift 2 ;;
		--no-pkgman) use_pkgman=0; shift ;;
		--heap) [ $# -ge 2 ] || die "--heap needs a size in MB"; heap=$2; shift 2 ;;
		--force) force=1; shift ;;
		--uninstall) uninstall=1; shift ;;
		-h|--help) sed -n '2,46p' "$0"; exit 0 ;;
		*) die "unknown option: $1 (try --help)" ;;
	esac
done

bindir=$prefix/bin
libdir=$prefix/lib/claude-code
shimdir=$prefix/lib/claude_code

if [ "$uninstall" = 1 ]; then
	note "removing $bindir/claude"
	rm -f "$bindir/claude"
	note "removing $libdir"
	rm -rf "$libdir"
	note "removing $shimdir"
	rm -rf "$shimdir"
	echo
	pkgs="nodejs20 ripgrep"
	case $(getarch 2>/dev/null) in
		x86_gcc2|x86) pkgs="nodejs20_x86 ripgrep_x86" ;;
		arm64) pkgs="nodejs_bin ripgrep" ;;
	esac
	echo "Done. The pkgman packages were left alone. To drop those too:"
	echo "  pkgman uninstall $pkgs"
	exit 0
fi

# RenkuOS still reports itself as Haiku.
[ "$(uname -s)" = Haiku ] || die "this installer is for RenkuOS or Haiku (found $(uname -s))"

# Secondary-arch packages on a gcc2 hybrid carry an _x86 suffix; a plain
# x86_64 install does not. arm64 has Node only as nodejs_bin, in the RENKU
# Apps repository. All three have been tested on RenkuOS.
ARM64_REPO=https://pkgman.rainygirl.com/arm64
arch=$(getarch 2>/dev/null || echo unknown)
case $arch in
	x86_gcc2|x86) nodepkg=nodejs20_x86 rgpkg=ripgrep_x86 bits=32 ;;
	x86_64) nodepkg=nodejs20 rgpkg=ripgrep bits=64 ;;
	arm64) nodepkg=nodejs_bin rgpkg=ripgrep bits=64 ;;
	*) die "unsupported architecture: $arch" ;;
esac

# 2.1.113 is where the npm package became a 24 KB stub that downloads a native
# binary. Refuse to install one of those unless the user insists.
newer_than_last_js() {
	[ "$CC_VERSION" = "$LAST_JS_VERSION" ] && return 1
	[ "$(printf '%s\n%s\n' "$CC_VERSION" "$LAST_JS_VERSION" | sort -V | tail -1)" = "$CC_VERSION" ]
}
if newer_than_last_js && [ "$force" = 0 ]; then
	die "$CC_VERSION is newer than $LAST_JS_VERSION, so it ships a native binary
       for linux/darwin only and will not run on Haiku. Use --force to try anyway."
fi

fetch() {
	# fetch URL OUTFILE
	if command -v curl >/dev/null 2>&1; then
		curl -fsSL -o "$2" "$1"
	elif command -v wget >/dev/null 2>&1; then
		wget -q -O "$2" "$1"
	else
		die "need curl or wget to download; try: pkgman install wget"
	fi
}

ensure_pkg() {
	# ensure_pkg COMMAND PACKAGE
	command -v "$1" >/dev/null 2>&1 && return 0
	[ "$use_pkgman" = 1 ] || die "$1 not found and --no-pkgman was given (pkgman install $2)"
	note "installing $2"
	pkgman install -y "$2" || die "pkgman could not install $2"
	command -v "$1" >/dev/null 2>&1 || die "$2 installed but $1 is still not on PATH"
}

# nodejs_bin lives in the RENKU Apps repository, which not every arm64
# image has configured.
if [ "$arch" = arm64 ] && [ "$use_pkgman" = 1 ] &&
	! command -v node >/dev/null 2>&1 &&
	! pkgman list-repos 2>/dev/null | grep -q "$ARM64_REPO"; then
	note "adding the RENKU Apps repository ($ARM64_REPO) for nodejs_bin"
	pkgman add-repo "$ARM64_REPO" || die "pkgman could not add $ARM64_REPO"
fi

ensure_pkg node "$nodepkg"
if [ "$arch" = arm64 ] && ! command -v rg >/dev/null 2>&1 &&
	{ [ "$use_pkgman" = 0 ] || ! pkgman install -y "$rgpkg"; }; then
	die "no rg. On arm64 ripgrep may not be in a repository yet: build it
       with ripgrep-arm64/ in this repository, then
       pkgman install ./ripgrep-<version>-arm64.hpkg"
fi
ensure_pkg rg "$rgpkg"

node_major=$(node -p "process.versions.node.split('.')[0]" 2>/dev/null) ||
	die "node is on PATH but does not run"
[ "$node_major" -ge 18 ] ||
	die "Claude Code $CC_VERSION needs Node 18 or newer, found $(node -v)"
note "node $(node -v) ($(node -p 'process.platform + "/" + process.arch'))"

# Claude Code talks to its API over TLS, through the OpenSSL built into Node.
# nodejs_bin 24.21.0-3 on arm64 has a broken one, built with the 32-bit x86
# configuration under its arm64 assembly: EC keys are "not on curve" and the
# first TLS context never comes back, so Claude Code would hang at start
# (fixed in 24.21.0-4). An EC key pair is the quick test: it fails at once
# and needs no network.
node -e "require('crypto').generateKeyPairSync('ec', {namedCurve: 'P-256'})" \
	>/dev/null 2>&1 < /dev/null ||
	die "this node's built-in OpenSSL is broken (an EC key pair fails), so
       Claude Code could not reach its API. On arm64 this is nodejs_bin
       24.21.0-3: pkgman update nodejs_bin (24.21.0-4 or later has the fix)."
note "ripgrep $(rg --version | head -1 | sed 's/^ripgrep //; s/ .*//')"

mkdir -p "$bindir" "$prefix/lib"

tmp=$(mktemp -d "${TMPDIR:-/tmp}/haiku-claude.XXXXXX") || die "cannot create a temp directory"
trap 'rm -rf "$tmp"' EXIT INT TERM

url=$REGISTRY/@anthropic-ai/claude-code/-/claude-code-$CC_VERSION.tgz
note "downloading claude-code $CC_VERSION"
fetch "$url" "$tmp/cc.tgz" || die "download failed: $url"

note "unpacking into $libdir"
tar xzf "$tmp/cc.tgz" -C "$tmp" || die "the download is not a valid tarball"
[ -f "$tmp/package/cli.js" ] ||
	die "$CC_VERSION has no cli.js - it is a native-binary release, not a JS one"
rm -rf "$libdir"
mv "$tmp/package" "$libdir"

# The vendored ripgrep and JetBrains plugin are linux/darwin payload, ~40 MB
# of it, and nothing here can run them.
rm -rf "$libdir/vendor"

# Node's own default old-space limit on 32-bit is about 522 MB, and that - not
# physical memory - is what Claude Code runs into first. Swap cannot raise a
# limit V8 imposes on itself, so raise it explicitly. Stay well short of where
# a 2 GB machine starts thrashing: 1 GB of live heap was reachable there, but
# only just.
#
# 64-bit Node (x86_64, arm64) already sizes its limit from RAM (2 GB on a
# 4 GB machine), so the 32-bit cap would only lower it there. Leave it alone.
if [ -z "$heap" ] && [ "$bits" = 64 ]; then
	heap=0
fi
if [ -z "$heap" ]; then
	ram_bytes=$(sysinfo -mem 2>/dev/null | sed -n '1s#.*/[[:space:]]*\([0-9][0-9]*\).*#\1#p')
	if [ -n "${ram_bytes:-}" ] && [ "$ram_bytes" -gt 0 ] 2>/dev/null; then
		heap=$(( ram_bytes / 1048576 * HEAP_SHARE / 100 ))
		[ "$heap" -gt "$HEAP_CAP_MB" ] && heap=$HEAP_CAP_MB
	else
		heap=0
		note "cannot read total RAM; leaving Node's default heap limit alone"
	fi
fi
[ "$heap" -ge 0 ] 2>/dev/null || die "--heap wants a number of megabytes, got: $heap"

# Claude Code finds the children of a command it cancels with GNU ps
# (ps -o pid --no-headers --ppid TEAM). Haiku's ps answers with text that
# sends it into an endless loop, until no command or hook can start any more.
# The launcher puts this shim first on PATH; it answers that question with
# ps-children (built when there is a C compiler) or with "none". The copies
# below are package/ps-shim/ps and ps-children.c; make-hpkg.sh checks they
# still match.
note "writing $shimdir"
rm -rf "$shimdir"
mkdir -p "$shimdir"
cat > "$shimdir/ps" <<'PS_SHIM'
#!/bin/sh
# ps - put first on PATH by the claude launcher, for Claude Code only.
#
# Claude Code finds the children of a command it cancels with GNU ps:
#   ps -o pid --no-headers --ppid TEAM
# Haiku's ps does not know these options: it prints its system info and
# exits 0, and Claude then takes every number in that text for a child and
# asks again for each, without end, until it runs out of file descriptors
# and can start no command or hook any more. So that form is answered here,
# with ps-children (the real children, from the kernel) or, without it, with
# "none" and exit 1: then only the command's shell is killed. Anything else
# goes to the system's ps.
ppid=
prev=
for arg in "$@"; do
	[ "$prev" = --ppid ] && ppid=$arg
	prev=$arg
done
[ -n "$ppid" ] || exec /bin/ps "$@"

dir=${0%/*}
case $(getarch 2>/dev/null) in
	x86_gcc2|x86) helper=$dir/ps-children.x86 ;;
	*) helper=$dir/ps-children.$(getarch 2>/dev/null) ;;
esac
[ -x "$helper" ] || helper=$dir/ps-children
[ -x "$helper" ] && exec "$helper" "$ppid"
exit 1
PS_SHIM
chmod +x "$shimdir/ps"
cat > "$tmp/ps-children.c" <<'PS_CHILDREN_C'
/*
 * ps-children - print the teams whose parent is the given team, one per
 * line, as `ps -o pid --no-headers --ppid TEAM` does with GNU ps. Exits 1
 * when there are none, as GNU ps does.
 *
 * Claude Code kills a command's process tree that way (its bundled
 * tree-kill). Haiku's ps knows none of those options, prints its system
 * info and exits 0, and tree-kill then takes every number in that text for
 * a child and asks again for each, without end: Claude runs out of file
 * descriptors and can start no command and no hook any more.
 *
 * SPDX-License-Identifier: MIT
 */
#include <OS.h>
#include <stdio.h>
#include <stdlib.h>

int
main(int argc, char** argv)
{
	char* end;
	long parent;
	int32 cookie = 0;
	team_info info;
	int found = 0;

	if (argc != 2 || argv[1][0] == '\0') {
		fprintf(stderr, "usage: ps-children TEAM\n");
		return 2;
	}
	parent = strtol(argv[1], &end, 10);
	if (*end != '\0')
		return 1;

	while (get_next_team_info(&cookie, &info) == B_OK) {
		if (info.parent == parent) {
			printf("%ld\n", (long)info.team);
			found = 1;
		}
	}
	return found ? 0 : 1;
}
PS_CHILDREN_C
for cc in gcc cc; do
	if command -v $cc >/dev/null 2>&1 &&
		$cc -O2 -o "$shimdir/ps-children" "$tmp/ps-children.c" 2>/dev/null; then
		break
	fi
done
if [ -x "$shimdir/ps-children" ]; then
	note "ps shim: with ps-children"
else
	note "ps shim: no C compiler, so a cancelled command's children are left running"
	note "  (pkgman install haiku_devel, then run this again, to build ps-children)"
fi

note "writing $bindir/claude"
{
	echo '#!/bin/sh'
	echo "# Claude Code on RenkuOS/Haiku. Installed by renkuos-claude-cli/install.sh."
	echo '#'
	echo "# There is no Claude Code binary for this OS, so this runs the last"
	echo "# pure-JS npm release ($CC_VERSION) on the pkgman Node."
	echo '#'
	echo "# USE_BUILTIN_RIPGREP=0  the vendored ripgrep is linux/darwin-only; use the"
	echo "#                        pkgman ripgrep instead."
	echo "# DISABLE_AUTOUPDATER=1  an update would replace this with a native binary"
	echo "#                        that cannot execute here."
	echo 'export USE_BUILTIN_RIPGREP=0'
	echo 'export DISABLE_AUTOUPDATER=1'
	if [ "$heap" -gt 0 ]; then
		echo ''
		echo "# 32-bit Node caps the V8 old-space heap near 522 MB by default, which is"
		echo "# the ceiling Claude Code hits on a big context. Raise it, but leave an"
		echo "# explicit NODE_OPTIONS alone so it can still be overridden per run."
		echo 'case "${NODE_OPTIONS-}" in'
		echo '	*max-old-space-size*) ;;'
		echo "	*) NODE_OPTIONS=\"--max-old-space-size=$heap \${NODE_OPTIONS-}\"; export NODE_OPTIONS ;;"
		echo 'esac'
		echo ''
	fi
	echo "# Claude Code's question to GNU ps sends Haiku's ps into an endless loop;"
	echo "# the shim in $shimdir answers it."
	echo "PATH=\"$shimdir:\$PATH\"; export PATH"
	echo "# /login listens on localhost. Where that resolves to ::1 first it fails:"
	echo "# Node cannot listen on IPv6 here (EINVAL)."
	echo "exec node --dns-result-order=ipv4first \"$libdir/cli.js\" \"\$@\""
} > "$bindir/claude"
chmod +x "$bindir/claude"
if [ "$heap" -gt 0 ]; then
	note "V8 old-space limit: $heap MB (change with --heap, or NODE_OPTIONS at runtime)"
fi

installed=$("$bindir/claude" --version 2>&1) || die "installed, but it will not start: $installed"
note "$installed"

echo
echo "Installed to $libdir"
case ":$PATH:" in
	*":$bindir:"*) echo "Run: claude" ;;
	*) echo "Run: $bindir/claude"
	   echo "($bindir is not on your PATH)" ;;
esac
echo
echo "First run walks through a theme picker, then /login. Over ssh there is"
echo "no browser to hand off to, so copy the login URL to another machine and"
echo "paste the code back."
