# RenkuOS에서 Claude Code 쓰기

Anthropic의 Claude Code를 RenkuOS(와 Haiku)에서 네이티브로 돌리는 비공식 설치
스크립트입니다. 32비트 x86(`x86_gcc2`), `x86_64`, `arm64`를 지원합니다(arm64는
`nodejs_bin` 24.21.0-4 이상이 필요합니다. [arm64](#arm64)를 참고하세요).

포크도 패치도 아닙니다. 아직 순수 JavaScript였던 마지막 릴리스의 npm tarball을
그대로 받아서, HaikuPorts가 이미 제공하는 Node 위에서 실행할 뿐입니다.

English version: [README.md](README.md).

## 공식 설치 스크립트가 안 되는 이유

```
$ wget -q -O - https://claude.ai/install.sh | bash
Unsupported operating system: Haiku. See https://code.claude.com/docs for supported platforms.
```

`https://claude.ai/install.sh`는 플랫폼별 네이티브 바이너리를 하나씩 받아오는데,
지원 목록이 `darwin-{x64,arm64}`, `linux-{x64,arm64}`와 그 musl/윈도우 변종뿐입니다.
Haiku 빌드는 없고, 32비트 빌드는 어느 OS용도 없습니다. 이 바이너리는 Bun으로
컴파일되어 있고 Bun의 x86 하한선이 Nehalem이라, 설령 리눅스 호환 계층이 있다
해도 32비트 머신에서는 소용이 없습니다.

npm도 우회로가 못 됩니다. **v2.1.113**부터 npm 패키지는 24KB짜리 껍데기이고,
`postinstall`이 위와 똑같은 네이티브 바이너리를 받아다 놓을 뿐입니다.

최신 바이너리에서 JavaScript를 꺼내 Node로 돌리는 것도 안 됩니다.
**v2.1.357**(2026-12-23 확인)의 `linux-x64` 바이너리는 311MB짜리 Bun 실행 파일인데,
애플리케이션 코드가 x86-64 기계어로 AOT 컴파일되어 있습니다. 내장 모듈 테이블의
`cli` 항목에는 소스도 바이트코드도 없고, 데이터로 남은 건 Markdown과 기타
에셋뿐입니다. 그리고 RenkuOS에는 그 바이너리를 직접 돌릴 Linux 바이너리 호환
계층이 없습니다.

## 되는 방법

**v2.1.112**까지는 `@anthropic-ai/claude-code`가 의존성 없는 `cli.js` 번들 하나였고
`engines`도 `node >=18.0.0`이었습니다. HaikuPorts에는 두 아키텍처 모두 Node
20.15.1이 있습니다(`x86_gcc2`는 `nodejs20_x86`, `x86_64`는 `nodejs20`). 이 둘을
붙이면 TUI, 테마 선택, 툴 호출까지 다 돕니다.

```
$ node -p "process.platform + '/' + process.arch"
haiku/ia32                      # x86_gcc2
haiku/x64                       # x86_64
$ claude --version
2.1.112 (Claude Code)
```

## 설치

### 패키지로

`claude_code` 패키지가 RenkuOS 패키지 저장소
(`https://pkgman.rainygirl.com/arm64`, `/x86_64`, `/x86_gcc2`)에 있습니다.
R AppMarket에서 설치하거나 다음 명령을 쓰세요.

```sh
pkgman install claude_code
```

Node와 ripgrep도 함께 설치됩니다. Claude Code 본체는 Anthropic의 약관상
재배포할 수 없어 패키지에 들어 있지 않습니다. `claude`를 처음 실행하면
`install.sh`와 같은 npm 파일(19 MB)을 받아 SHA-512를 확인하고
`~/config/non-packaged/lib/claude-code`에 풉니다. 패키지를 제거해도 이 폴더는
남으니 직접 지우세요. 패키지는 `tools/make-hpkg.sh`로 만듭니다.

`install.sh`가 `~/config/non-packaged/bin`에 넣은 `claude`가 있으면 PATH에서
그쪽이 먼저이고, 패키지와 함께 있어도 그대로 동작합니다.

### 스크립트로

RenkuOS 머신에서:

```sh
./install.sh
```

Node 20과 ripgrep이 없으면 `pkgman`으로 설치하고(`x86_gcc2`는 `nodejs20_x86`,
`ripgrep_x86`, `x86_64`는 `nodejs20`, `ripgrep`), Claude Code를
`~/config/non-packaged/lib/claude-code`에 풀고, 런처를
`~/config/non-packaged/bin/claude`에 씁니다. 이 경로는 기본 PATH에 이미 포함되어
있습니다.

```sh
claude
```

첫 실행에서 테마를 고르고 `/login`으로 넘어갑니다. ssh로 접속했다면 넘겨줄
브라우저가 없으니, 로그인 URL을 다른 기기에 복사해서 열고 코드를 붙여넣으세요.

제거:

```sh
./install.sh --uninstall
```

## 옵션

```
--version VER   설치할 Claude Code 버전 (기본값 2.1.112). 이보다 높으면
                네이티브 전용이라 여기서 실행되지 않습니다.
--prefix DIR    설치 루트 (기본값 ~/config/non-packaged)
--no-pkgman     pkgman을 호출하지 않음. node나 ripgrep이 없으면 실패
--heap MB       런처의 V8 old-space 상한 (기본값: x86_gcc2는 RAM의 40%,
                최대 1024. x86_64는 Node 자체 기본값). 0이면 Node 기본값 유지
--force         네이티브 전용으로 보이는 버전도 강행
--uninstall     런처와 번들 제거
```

## 런처가 설정하는 것

```sh
export USE_BUILTIN_RIPGREP=0
export DISABLE_AUTOUPDATER=1
exec node ~/config/non-packaged/lib/claude-code/cli.js "$@"
```

- `USE_BUILTIN_RIPGREP=0` - npm 패키지에 들어 있는 ripgrep은 linux/darwin
  빌드뿐입니다. 설치 스크립트는 그 `vendor/` 트리를 지우고(여기서 실행할 수
  없는 바이너리와 JetBrains jar 약 34MB. 48MB -> 14MB로 줄어듭니다)
  pkgman으로 설치한 ripgrep을 쓰도록 합니다.
- `DISABLE_AUTOUPDATER=1` - **없으면 안 됩니다.** 이게 없으면 Claude Code가
  스스로 2.1.113 이상으로 업데이트하는데, 그건 네이티브 바이너리 래퍼라
  그 시점부터 아예 실행이 안 됩니다.
- `PATH` 맨 앞에 `ps` 대체 스크립트를 둡니다(패키지는 `lib/claude_code`,
  스크립트 설치는 `~/config/non-packaged/lib/claude_code`). Claude Code는
  명령을 취소할 때(Esc, 병렬 도구 호출 하나의 실패, 시간 초과) 그 명령의
  자식 프로세스를 GNU ps로 찾습니다: `ps -o pid --no-headers --ppid TEAM`.
  Haiku의 ps는 이 옵션을 모르면서 시스템 정보를 출력하고 0으로 끝나고,
  Claude Code는 그 안의 숫자를 모두 자식으로 여겨 하나하나 다시 묻기를
  끝없이 반복합니다. 몇 분 안에 파일 디스크립터가 바닥나서, 그 뒤로는 모든
  Bash 명령이 `Exit code 1`로, 훅은 `Cannot read properties of undefined
  (reading 'setEncoding')`로, 파일 열기는 `EMFILE`로 실패합니다. 대체
  스크립트는 이 형식만 `ps-children`(커널의 `team_info.parent`로 팀의 자식을
  알려 주는 작은 프로그램)으로 답하고, 나머지는 `/bin/ps`로 넘깁니다.
  패키지에는 x86_64, arm64, x86용이 들어 있고, 스크립트 설치는 C 컴파일러가
  있으면 빌드합니다. 컴파일러가 없으면 "없음"으로 답해서 반복은 멈추지만,
  취소한 명령의 자식 프로세스는 남습니다.

## 제약

- **2.1.112에 고정됩니다.** Claude Code가 Bun 바이너리로 배포되는 한 업그레이드
  경로가 없습니다. 그 이후에 추가된 기능은 여기 없습니다.
- **메모리가 가장 빡빡한 제약입니다.** 아래를 참고하세요.
- `curl`이 없는 이미지도 있습니다. Claude Code 자체는 필요 없지만, Claude에게
  시키는 셸 명령이 필요로 할 수 있습니다 - `pkgman install curl`.
- 테스트한 환경:
  - `x86_gcc2`: Haiku R1~beta6 (hrev99002), 실기. 로그인과 툴 호출까지.
  - `x86_64`: RenkuOS hrev60072+221, QEMU (2026-12-23). 설치,
    `claude --version`, 테마 선택을 거쳐 `/login` URL이 나오는 화면까지,
    `--uninstall`. 로그인한 세션은 `x86_64`에서 아직 돌려보지 않았습니다.
  - `arm64`: RenkuOS hrev60072+2419(CI 이미지), QEMU (2026-12-23),
    `nodejs_bin` 24.21.0-4와 아래의 ripgrep. 설치, `claude --version`, TUI,
    가짜 Messages API로 프롬프트·권한 요청·도구 호출, `claude -p`로 실제
    API에 TLS 연결(더미 키라 "Invalid API key"). 로그인은 하지 않았습니다.

## arm64

`install.sh`는 arm64를 압니다. Node는 RENKU Apps 저장소
(`https://pkgman.rainygirl.com/arm64`)의 `nodejs_bin`(Node 24.21.0)이고, node가
없는데 그 저장소가 설정되어 있지 않으면 설치 스크립트가 추가합니다. 힙 상한은
`x86_64`처럼 Node에 맡깁니다.

**`nodejs_bin` 24.21.0-4 이상이 필요합니다.** 24.21.0-3에 내장된 OpenSSL은
잘못된 설정으로 컴파일되어 있었습니다. Node의 `deps/openssl/config/*.h`는
`__linux`와 CPU 종류로 플랫폼별 OpenSSL 설정을 고르고, 그 밖의 경우에는
Haiku를 포함해 모두 `linux-elf`(32비트 x86) 설정으로 넘어갑니다. 그래서
OpenSSL의 C 코드는 `BN_ULONG`을 32비트로, arm64 어셈블리는 64비트 워드로 다뤄
몽고메리 곱셈 결과가 전부 틀렸습니다. EC 키 생성 실패(`point is not on
curve`), 끝나지 않는 RSA 키 생성, 돌아오지 않는 `tls.createSecureContext()`,
`tls`를 불러온 뒤 종료 시 멈춤(그래서 `claude --version`도 버전을 찍고 멈춤)이
모두 이 때문이었습니다. 수정은
[renkuos-nodejs](https://github.com/rainygirl/renkuos-nodejs)의 revision 4에
있습니다.

`install.sh`는 여전히 설치 전에 node의 OpenSSL을 검사하고(EC 키 쌍. 네트워크
없이 바로 실패합니다), 이 버그가 있는 node라면 멈추는 런처를 남기는 대신 안내
메시지를 내고 중단합니다.

ripgrep: arm64 패키지는 아직 어느 저장소에도 없습니다.
[`ripgrep-arm64/`](ripgrep-arm64)가 RenkuOS arm64에서 ripgrep 14.1.1을 네이티브로
빌드하고(`rust_bin` 1.90.0, crate는 미리 받아 두어 네트워크 불필요)
`ripgrep-14.1.1-1-arm64.hpkg`로 패키징합니다. `rg`가 없으면 설치 스크립트가 그렇다고 알리고 멈춥니다.

```sh
ripgrep-arm64/fetch-source.sh                   # cargo가 있는 아무 머신
sh build-native.sh ripgrep-14.1.1-vendored.tgz  # RenkuOS arm64에서
ripgrep-arm64/make-hpkg.sh BUILDDIR             # 여기서, 또는 RenkuOS에서
pkgman install ./ripgrep-14.1.1-1-arm64.hpkg    # RenkuOS arm64에서
```

그곳에서 테스트한 것: 빌드(41초), `rg --version`(NEON), 한글이 든 검색,
`--files`, 패키지 설치, `rg` 없이 `install.sh`(안내를 내고 멈춤), `rg`와 node
24.21.0-3일 때(OpenSSL 검사에서 멈춤), node 24.21.0-4일 때(설치됨),
`--uninstall`.

## 메모리, 그리고 스왑이 답이 아닌 이유

2GB Haiku 머신에서 실측한 값입니다.

| | |
|---|---|
| 전체 RAM | 2038 MB |
| 스왑 (Haiku 기본값, `/var/swap`) | 2038 MB, 이미 활성화됨 |
| Node 20 ia32 기본 old-space 힙 | **522 MB** |
| 실제로 도달 가능한 라이브 힙 | 약 1GB, 그 이상은 스래싱 |

먼저 부딪히는 OOM은 물리 메모리가 아니라 **V8이 스스로 정한 힙 상한**입니다.
V8은 `max-old-space-size`에 도달하면 RAM이나 스왑이 아무리 남아 있어도
`JavaScript heap out of memory`로 죽습니다. 스스로 건 제한이라 스왑을 늘려도
움직이지 않습니다.

게다가 Haiku는 설치 시점에 RAM 크기만큼 스왑 파일을 이미 만들어 둡니다.
대부분의 머신에서는 추가할 것도 없습니다. 확인:

```sh
ls -l /var/swap
```

바꾸려면 **VirtualMemory** 환경설정 패널을 쓰면 됩니다
(`~/config/settings/kernel/drivers/virtual_memory`에 기록되고, 재부팅이
필요합니다).

실제로 도움이 되는 건 상한을 올리는 것이고, 설치 스크립트가 이제 그렇게 합니다.
`x86_gcc2`에서는 런처에 `--max-old-space-size`를 RAM의 40%(최대 1024MB)로
설정합니다.

```
==> V8 old-space limit: 814 MB
```

설치 시 `--heap MB`로 바꾸거나(`--heap 0`이면 Node 기본값 유지), 실행할 때마다
`NODE_OPTIONS`로 덮어쓸 수 있습니다. 런처는 사용자가 지정한 값을 일부러 건드리지
않습니다.

```sh
NODE_OPTIONS=--max-old-space-size=1200 claude
```

더 올리지 않는 이유: Haiku의 32비트 사용자 주소 공간은 2GB 근처가 한계이고, 그
전에 2GB 머신은 *물리* 메모리가 먼저 바닥나 페이징을 시작합니다. 라이브 JS
객체를 계속 붙잡는 테스트에서 1GB까지는 21초 만에 도달했지만, 그다음 32MB는
4분이 지나도 들어오지 않았습니다. 스왑이 개입하는 지점이 바로 여기이고, 빠른
크래시를 쓸 수 없는 머신으로 바꿔줄 뿐입니다. 40% 기본값은 힙을 RAM 안에
유지합니다.

`x86_64`에는 해당하지 않습니다. 64비트 Node는 RAM에 맞춰 상한을 스스로 정하므로
(4GB 머신에서 2095MB) 런처가 건드리지 않습니다. 32비트용 상한을 걸면 오히려
낮아질 뿐입니다.

## 라이선스

`install.sh`와 문서는 MIT입니다. [LICENSE](LICENSE)를 참고하세요.

Claude Code 자체는 오픈소스가 아니고 여기에 재배포하지도 않습니다. 설치 시점에 npm tarball을 그대로 받아올 뿐이며, 사용은 Anthropic의 [Commercial Terms of Service](https://www.anthropic.com/legal/commercial-terms)를 따릅니다. Node.js와 ripgrep은 HaikuPorts에서 각자의 라이선스로 받아옵니다.

이 프로젝트는 Anthropic과 무관하며 공식 지원되지도 않습니다. 
