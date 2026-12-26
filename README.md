# Claude Code on RenkuOS

An unofficial installer that gets Anthropic's Claude Code running natively on
RenkuOS (and Haiku): 32-bit x86 (`x86_gcc2`), `x86_64` and `arm64` (with
`nodejs_bin` 24.21.0-4 or later, see [arm64](#arm64)).

Nothing here is a fork or a patch. It installs the unmodified npm tarball of
the last release that was still plain JavaScript, and runs it on the Node that
HaikuPorts already ships.

Korean version of this document: [README.ko.md](README.ko.md).

## Why the official installer cannot work

```
$ wget -q -O - https://claude.ai/install.sh | bash
Unsupported operating system: Haiku. See https://code.claude.com/docs for supported platforms.
```

`https://claude.ai/install.sh` downloads one native binary per platform, and
the platform list is `darwin-{x64,arm64}`, `linux-{x64,arm64}` and their musl
and Windows variants. There is no Haiku build, and no 32-bit build of any
kind. The binary is compiled with Bun, whose x86 floor is Nehalem, so even a
Linux compatibility layer would not help a 32-bit machine.

npm is not a way around it either: from **v2.1.113** the npm package is a 24 KB
stub whose `postinstall` copies one of those same native binaries into place.

Nor can the JavaScript be lifted out of a current binary and run on Node. As
of **v2.1.357** (checked 2026-12-23) the `linux-x64` binary is a 311 MB Bun
executable whose application code is compiled ahead of time to x86-64 machine
code: the `cli` entry in its embedded module table has no source and no
bytecode; what is left as data is Markdown and other assets. And
RenkuOS has no Linux binary compatibility layer to run the binary itself.

## What does work

Up to and including **v2.1.112**, `@anthropic-ai/claude-code` was a single
bundled `cli.js` with no dependencies and `engines: node >=18.0.0`. HaikuPorts
has Node 20.15.1 for both architectures (`nodejs20_x86` on `x86_gcc2`,
`nodejs20` on `x86_64`). Put those two together and Claude Code runs - TUI,
theme picker, tool calls and all.

```
$ node -p "process.platform + '/' + process.arch"
haiku/ia32                      # x86_gcc2
haiku/x64                       # x86_64
$ claude --version
2.1.112 (Claude Code)
```

## Install

### As a package

`claude_code` is in the RenkuOS package repository
(`https://pkgman.rainygirl.com/arm64`, `/x86_64` or `/x86_gcc2`): install it
from R AppMarket, or with

```sh
pkgman install claude_code
```

It brings Node and ripgrep along. Claude Code itself is not in the package,
because Anthropic's terms do not allow redistributing it: the first run of
`claude` downloads the same npm tarball as `install.sh` (19 MB), checks its
SHA-512 and unpacks it to `~/config/non-packaged/lib/claude-code`. That
folder stays when the package is uninstalled; delete it by hand.
`tools/make-hpkg.sh` builds the package.

A `claude` that `install.sh` put into `~/config/non-packaged/bin` comes first
on the PATH and keeps working next to the package.

### With the script

On the RenkuOS machine:

```sh
./install.sh
```

It installs Node 20 and ripgrep through `pkgman` if they are missing
(`nodejs20_x86` and `ripgrep_x86` on `x86_gcc2`, `nodejs20` and `ripgrep` on
`x86_64`), unpacks Claude Code into `~/config/non-packaged/lib/claude-code`,
and writes a launcher to `~/config/non-packaged/bin/claude`, which is already
on the default PATH.

```sh
claude
```

First run walks you through the theme picker and then `/login`. Over ssh there
is no browser to hand off to, so copy the login URL to another machine and
paste the code back.

To remove it:

```sh
./install.sh --uninstall
```

## Options

```
--version VER   Claude Code version (default: 2.1.112). Later releases are
                native-only and cannot run here.
--prefix DIR    install root (default: ~/config/non-packaged)
--no-pkgman     never call pkgman; fail if node or ripgrep is missing
--heap MB       V8 old-space limit in the launcher (default: 40% of RAM,
                capped at 1024, on x86_gcc2; Node's own default on x86_64).
                0 leaves Node's default alone
--force         install even if the version asked for looks native-only
--uninstall     remove the launcher and the bundle
```

## What the launcher sets, and why

```sh
export USE_BUILTIN_RIPGREP=0
export DISABLE_AUTOUPDATER=1
exec node ~/config/non-packaged/lib/claude-code/cli.js "$@"
```

- `USE_BUILTIN_RIPGREP=0` - the npm package vendors ripgrep for linux and
  darwin only. The installer deletes that `vendor/` tree (it is ~34 MB of
  binaries and JetBrains jars that cannot run here, taking the install from
  48 MB down to 14 MB) and points Claude Code at the pkgman ripgrep instead.
- `DISABLE_AUTOUPDATER=1` - **load-bearing.** Without it Claude Code updates
  itself to 2.1.113 or later, which is the native-binary wrapper, and then
  nothing runs at all.
- `PATH` starts with a `ps` shim (`lib/claude_code` in the package,
  `~/config/non-packaged/lib/claude_code` from the script). When Claude Code
  cancels a command - you press Esc, a parallel tool call fails, a command
  times out - it looks for the command's children with GNU ps:
  `ps -o pid --no-headers --ppid TEAM`. Haiku's ps knows none of those
  options, prints its system info and exits 0, and Claude Code takes every
  number in that text for a child and asks again for each, without end.
  Within minutes it runs out of file descriptors: every Bash command then
  fails with `Exit code 1`, hooks with `Cannot read properties of undefined
  (reading 'setEncoding')`, and files with `EMFILE`. The shim answers that one
  form with `ps-children`, a small program that lists a team's children from
  the kernel (`team_info.parent`), and passes everything else to `/bin/ps`.
  The package carries it for x86_64, arm64 and x86; the script builds it if
  there is a C compiler, and without one the shim answers "none", so the
  loop stops but a cancelled command's children keep running.

## Limits

- **You are pinned to 2.1.112.** There is no upgrade path while Claude Code
  ships as a Bun binary. Features added after that release are not here.
- **Memory is the tightest constraint.** See below.
- Some images have no `curl`. Claude Code does not need it, but shell
  commands you ask Claude to run might - `pkgman install curl`.
- Tested:
  - `x86_gcc2`: Haiku R1~beta6 (hrev99002) on real hardware, including
    logging in and tool calls.
  - `x86_64`: RenkuOS hrev60072+221 in QEMU (2026-12-23). Install,
    `claude --version`, the TUI through the theme picker and up to the
    `/login` URL, `--uninstall`. A logged-in session has not been tried on
    `x86_64` yet.
  - `arm64`: RenkuOS hrev60072+2419 (CI image) in QEMU (2026-12-23), with
    `nodejs_bin` 24.21.0-4 and the ripgrep below. Install,
    `claude --version`, the TUI, a prompt, a permission prompt and a tool
    call against a stand-in Messages API, and `claude -p` reaching the real
    API over TLS (a dummy key: "Invalid API key"). Not logged in.

## arm64

`install.sh` knows arm64: Node is `nodejs_bin` (Node 24.21.0) from the RENKU
Apps repository, `https://pkgman.rainygirl.com/arm64`, which the installer
adds if node is missing and the repository is not configured. The heap is left
to Node, as on `x86_64`.

**It needs `nodejs_bin` 24.21.0-4 or later.** 24.21.0-3's built-in
OpenSSL was compiled with the wrong configuration: Node's
`deps/openssl/config/*.h` pick a platform's OpenSSL config by
`__linux` + CPU and fall back to `linux-elf` (32-bit x86) for anything else,
Haiku included. So OpenSSL's C code had 32-bit `BN_ULONG`s while its arm64
assembly works on 64-bit words: every Montgomery multiplication came out
wrong. EC keys failed (`point is not on curve`), RSA key generation never
ended, `tls.createSecureContext()` never returned, and node hung at exit
once `tls` was loaded, so `claude --version` printed and then hung. The fix
is in [renkuos-nodejs](https://github.com/rainygirl/renkuos-nodejs)
(revision 4).

`install.sh` still tests node's OpenSSL first (an EC key pair: it fails at
once, with no network) and stops with a message on a node that has the bug,
instead of leaving a launcher that hangs.

ripgrep: no repository has an arm64 package yet. [`ripgrep-arm64/`](ripgrep-arm64)
builds ripgrep 14.1.1 natively on RenkuOS arm64 (`rust_bin` 1.90.0,
crates vendored, no network) and packages it as
`ripgrep-14.1.1-1-arm64.hpkg`. Without `rg` the installer stops and says
so.

```sh
ripgrep-arm64/fetch-source.sh                   # any machine with cargo
sh build-native.sh ripgrep-14.1.1-vendored.tgz  # on RenkuOS arm64
ripgrep-arm64/make-hpkg.sh BUILDDIR             # here, or on RenkuOS
pkgman install ./ripgrep-14.1.1-1-arm64.hpkg    # on RenkuOS arm64
```

Tested there: the build (41 s), `rg --version` (NEON), a search with Korean
text, `--files`; installing the package; `install.sh` with no `rg` (stops
with the hint), with `rg` and node 24.21.0-3 (stops at the OpenSSL test),
with node 24.21.0-4 (installs), and `--uninstall`.

## Memory, and why swap is not the answer

On a 2 GB Haiku box, measured:

| | |
|---|---|
| Total RAM | 2038 MB |
| Swap (Haiku default, `/var/swap`) | 2038 MB, already enabled |
| Node 20 ia32 default old-space heap | **522 MB** |
| Live heap actually reachable | ~1 GB, then the machine thrashes |

The OOM you hit first is **V8's own heap ceiling, not physical memory**. When
V8 reaches `max-old-space-size` it aborts with `JavaScript heap out of memory`
no matter how much RAM or swap is sitting idle - the limit is self-imposed.
Adding swap does not move it.

Haiku already creates a swap file the size of RAM at install time, so on most
machines there is nothing to add anyway. Check with:

```sh
ls -l /var/swap
```

To change it, use the **VirtualMemory** preferences panel (it writes
`~/config/settings/kernel/drivers/virtual_memory`) and reboot.

What does help is raising the ceiling, which the installer now does on
`x86_gcc2`: it sets `--max-old-space-size` to 40% of RAM, capped at 1024 MB,
in the launcher.

```
==> V8 old-space limit: 814 MB
```

Override at install time with `--heap MB` (`--heap 0` leaves Node's default),
or per run with `NODE_OPTIONS`, which the launcher deliberately does not
clobber:

```sh
NODE_OPTIONS=--max-old-space-size=1200 claude
```

Why not higher: 32-bit user address space on Haiku tops out around 2 GB, and
long before that a 2 GB machine runs out of *physical* memory and starts
paging. In a test that held live JS objects, 1 GB was reached in 21 seconds
and the next 32 MB had not landed 4 minutes later. That is the point where
swap does get involved - and it turns a fast crash into an unusable machine,
which is not an improvement. The 40% default keeps the heap inside RAM.

On `x86_64` none of this applies: 64-bit Node sizes its own limit from RAM
(2095 MB on a 4 GB machine), so the launcher leaves it alone. The 32-bit cap
would only have lowered it.

## License

`install.sh` and the documentation are MIT. See [LICENSE](LICENSE).

Claude Code itself is not open source and is not redistributed here - the installer downloads the unmodified npm tarball at install time, and your use of it is governed by Anthropic's [Commercial Terms of Service](https://www.anthropic.com/legal/commercial-terms). Node.js and ripgrep come from HaikuPorts under their own licenses.

Not affiliated with or endorsed by Anthropic. Installing Claude Code this way is unsupported by its vendor.
