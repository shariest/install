# install

macOS를 초기화한 뒤 개발 환경과 사용하던 설정을 다시 갖추는 스크립트 모음입니다.

- `install.sh`: 개발 도구 설치, 덮개를 닫아도 잠들지 않게 하는 전원 설정
- `settings.sh`: 이전 맥에서 쓰던 키보드 단축키·입력·스크린샷·Dock·메뉴 막대·Finder 설정 옮기기

## 바로 실행

터미널에서 아래 명령을 붙여 넣으면 됩니다.

```bash
curl -fsSL https://raw.githubusercontent.com/shariest/install/main/install.sh | bash
```

```bash
curl -fsSL https://raw.githubusercontent.com/shariest/install/main/settings.sh | bash
```

처음에 체크박스 목록이 나옵니다. 모든 항목이 선택된 상태로 시작합니다.

| 키 | 동작 |
|---|---|
| ↑ ↓ | 이동 |
| Space | 선택/해제 |
| `a` | 전체 선택/해제 |
| Enter | 고른 항목 실행 |
| `q`, ESC | 아무것도 하지 않고 끝내기 |

한글 입력 상태의 `ㅁ`·`ㅂ`도 `a`·`q`로 받습니다. 고른 뒤에는 묻지 않고 끝까지 실행합니다. install.sh의 관리자 암호는 처음 필요할 때 한 번만 묻습니다. 끝나면 완료·건너뜀·실패 목록을 보여 주고, 다시 실행해도 됩니다.

## install.sh

| # | 항목 | 설치 방법 |
|---|---|---|
| 1 | Homebrew (Xcode Command Line Tools 포함) | 공식 설치 스크립트 |
| 2 | git | Homebrew (설치 전 자동 업데이트를 꺼서 빠르게) |
| 3 | nvm | GitHub 최신 릴리스 |
| 4 | Node.js | `nvm install node` (최신 버전) |
| 5 | Claude Code CLI | 공식 설치 스크립트 (Node 불필요) |
| 6 | Codex CLI | 공식 설치 스크립트 (Node 불필요) |
| 7 | pnpm | 공식 설치 스크립트 (Node 불필요) |
| 8 | TypeScript | pnpm 전역 설치 (Go로 만든 TypeScript 7 컴파일러) |
| 9 | GitHub CLI | 공식 `.pkg` |
| 10 | uv | 공식 설치 스크립트 |
| 11 | Python | `uv python install` (최신 정식 버전 하나, `python3`) |
| 12 | Rust | 공식 설치 스크립트 `rustup` (최신 안정판) |
| 13 | Go | 공식 `.pkg` (최신) |
| 14 | SDKMAN | 공식 설치 스크립트 |
| 15 | JDK 최신 LTS | SDKMAN으로 Temurin 설치 |
| 16 | Docker CLI + docker compose | 공식 바이너리 (엔진 없음) |
| 17 | 전원 연결 중 잠자기 안 함, standby 끔, TCP 연결 유지 | `pmset` |
| 18 | 덮개를 닫아도 잠들지 않게 | `pmset disablesleep` |

- **1·3·5·6·7·10·12·13·14번:** 셸 설정 파일 6개(`~/.zshenv`, `~/.zprofile`, `~/.zshrc`, `~/.bash_profile`, `~/.bashrc`, `~/.profile`)를 만듭니다. 이미 있는 파일은 내용을 그대로 둡니다.
  - `~/.zshrc`·`~/.bashrc`에 개발 도구 등록 코드를 한 번만 넣습니다. 그래서 zsh·bash 어느 터미널에서도 `brew`·`nvm`·`node`·`claude`·`codex`·`uv`·`python3`·`sdk`·`java`가 실행됩니다(`pnpm`·`tsc`·`cargo`·`go`는 아래 별도 블록과 Go 설치 파일이 등록).
  - 7번(pnpm)·12번(Rust)·13번(Go)은 각자 등록 블록을 따로 한 번 붙입니다. 이미 개발 도구 등록 코드가 들어 있는 맥에도 추가됩니다.
  - nvm·uv·SDKMAN·Claude Code·Codex·pnpm·rustup 설치 스크립트는 셸 설정 파일을 건드리지 않게 실행합니다.
- **5·6번:** Node가 필요 없는 단독 실행 파일을 `~/.local/bin`에 설치합니다. Node 버전을 바꾸거나 지워도 그대로 동작하고, 스스로 업데이트합니다.
  - 예전 install.sh가 npm으로 설치한 claude·codex가 있으면, 설치된 모든 Node 버전에서 지우고 `~/.nvm/default-packages`에서도 뺍니다. 남겨 두면 nvm 경로가 PATH 앞에 있어서 예전 npm판이 먼저 실행됩니다.
- **7·8번:** pnpm은 Node가 필요 없는 단독 실행 파일입니다. TypeScript는 pnpm 전역 패키지로 nvm의 Node 버전 폴더가 아니라 `~/Library/pnpm`에 설치되므로, Node 버전을 바꾸거나 지워도 그대로 남습니다.
  - `tsc`는 실행할 때 PATH에 있는 `node`로 시작만 하고, 컴파일은 Go로 만든 실행 파일이 합니다. 어느 Node 버전이든 하나는 있어야 합니다.
- **11번:** 그때의 최신 정식 버전(알파·RC 제외) 하나를 uv로 설치하고, `python3` 명령 하나만 `~/.local/bin`에 둡니다. macOS 기본 `/usr/bin/python3`보다 먼저 실행됩니다.
  - Python에는 LTS가 따로 없고, 마이너 버전마다 5년쯤 지원합니다.
  - 새 정식 버전이 나온 뒤 다시 실행하면 `python3`를 새 버전으로 바꿉니다. 예전 버전은 그 버전으로 만든 가상 환경이 깨지지 않게 지우지 않습니다.
- **12번:** `~/.cargo`·`~/.rustup`에 설치합니다. 이미 있으면 `rustup update`로 최신 안정판으로 올립니다. 컴파일할 때는 1번과 함께 설치되는 Xcode Command Line Tools의 링커를 씁니다.
- **13번:** 설치하기 전에 이전 `/usr/local/go`를 지우고 새로 넣으므로, 다시 실행하면 최신 버전으로 바뀝니다. `go` 명령은 설치 파일이 `/etc/paths.d/go`로 PATH에 넣고, `go install`로 설치한 명령이 들어가는 `~/go/bin`은 Go 등록 블록이 넣습니다.
- **14번:** SDKMAN 설치 스크립트는 bash로 실행하면 Bash 4 이상을 요구합니다(macOS 기본 bash는 3.2). 그래서 macOS 기본 zsh로 실행합니다.
- **15번:** 실행하는 시점의 최신 LTS 버전을 찾아서 설치합니다.
- **16번:** CLI만 설치합니다. 컨테이너는 `docker context`로 원격 서버의 Docker에서 실행합니다.
- **17번:** `sudo pmset -a standby 0`, `sudo pmset -a tcpkeepalive 1`, `sudo pmset -c sleep 0`을 실행합니다.
  - 오래 잠들면 디스크로 내려가는 대기 모드를 끕니다.
  - 잠든 동안에도 TCP 연결을 유지합니다.
  - 전원 어댑터에 연결돼 있으면 스스로 잠들지 않습니다.
- **18번:** 전원 연결 여부와 상관없이 잠들지 않습니다. 배터리 상태로 덮어 가방에 넣어도 켜져 있습니다. 되돌리려면 `sudo pmset -a disablesleep 0`을 실행합니다.
- **설치 후 직접 할 일:** `gh auth login`, `claude`·`codex` 첫 실행 때 로그인, 새 터미널 열기

## settings.sh

이전 맥(macOS 27)에서 읽은 값을 그대로 넣습니다.

| 분류 | 내용 |
|---|---|
| 단축키 | 한영 전환 `⇧Space`, 선택 영역 캡처 `⌃⌥⇧V`·`⌃⌥⇧C`, 캡처 옵션 `⌃⌥⇧X`, Spotlight `⌥Space`, Mission Control·Space 이동 `⌘`+방향키, 데스크탑 보기 `⌘D`, 꺼 둔 단축키 |
| 키보드 | 키 반복 가장 빠르게, F1·F2 등을 표준 기능 키로, 🌐 키로 이모티콘 및 기호 보기 |
| 텍스트 입력 | 자동 대문자·마침표·맞춤법 수정 끔 |
| 스크린샷 | 다운로드 폴더에 파일로 저장 |
| Dock | 자동 숨김 끔, 핫 코너(왼쪽 위 `⌃⌥⇧`+모서리 = 디스플레이 잠자기) |
| 메뉴 막대 | 배터리 잔량을 %로 보기 |
| Finder | 모든 확장자 보기, 숨김 파일 보기, 목록 보기, 추가된 날짜로 그룹 |

단축키·스크린샷·Dock·메뉴 막대·Finder 설정은 바로 반영됩니다. 키보드 항목은 로그아웃 후 반영됩니다.

## 요구 사항

- macOS (Apple Silicon, Intel)
- 일부 항목은 관리자 암호를 묻습니다.
