#!/bin/bash
#
# macOS 초기 개발 환경 설치
#
# 사용법: bash install.sh
# 항목마다 [Y/n]으로 묻는다. Enter 또는 y = 설치, n / no / ESC = 건너뛰고 다음 항목.
# 다시 돌려도 된다. Homebrew·SDKMAN은 이미 있으면 건너뛰고, 나머지는 최신 버전으로 덮어쓴다.

# ── 질문 받기·결과 요약 ──
# 항목마다 [Y/n]으로 묻고 실행한 뒤 결과를 요약한다. settings.sh 에도 같은 코드가 있으니 고칠 때 둘 다 고친다.

print_error() {
  printf '  \033[31m✗ %s\033[0m\n' "$1" >&2
}

# 한 글자씩 읽는다. ESC는 Enter 없이 바로 끝내야 해서 줄 단위 read를 쓰지 않는다.
# 백스페이스는 입력을 비우고 질문을 다시 그린다(한글은 글자 폭이 달라 한 글자 지우기가 어긋난다).
read_answer() {
  local question="$1" character
  answer_text=""
  while true; do
    IFS= read -rsn1 character < /dev/tty || { print_error "터미널 입력을 읽을 수 없습니다."; exit 1; }
    case "$character" in
      "")            echo; return ;;
      $'\e')         answer_text=$'\e'; echo "ESC"; return ;;
      $'\177'|$'\b') answer_text=""; printf '\r\033[K%s [Y/n] ' "$question" ;;
      *)             answer_text="$answer_text$character"; printf '%s' "$character" ;;
    esac
  done
}

# 진행하면 0, 건너뛰면 1.
ask() {
  local question="$1"
  # 앞 항목을 실행하는 동안 미리 눌러 둔 Enter가 이 질문의 "예"로 먹히지 않게 입력 버퍼를 비운다.
  /usr/bin/perl -MPOSIX -e 'POSIX::tcflush(0, POSIX::TCIFLUSH())' < /dev/tty 2>/dev/null
  while true; do
    printf '\n\033[1m%s\033[0m [Y/n] ' "$question"
    read_answer "$question"
    case "$answer_text" in
      ""|[yY]|[yY][eE][sS]|ㅛ|ㅛㄷㄴ) return 0 ;;
      [nN]|[nN][oO]|ㅜ|ㅜㅐ|$'\e')   return 1 ;;
    esac
    echo "  y 또는 n 으로 답해 주세요."
  done
}

print_group() {
  local title="$1"
  shift
  [ $# -eq 0 ] && return
  echo "$title"
  printf '  - %s\n' "$@"
}

# 인자: "라벨|함수" 목록. 질문은 "[번호/전체] <라벨>할까요?" 로 만든다.
# 실패한 항목이 하나라도 있으면 1을 돌려준다.
run_steps() {
  local total=$# index=0 step label function_name
  local completed_labels=() skipped_labels=() failed_labels=()

  # 질문 중 Ctrl+C로 끝나면 bash 3.2는 read -s 가 꺼 둔 터미널 echo를 되돌리지 않는다.
  trap 'stty echo icanon < /dev/tty 2>/dev/null; echo; exit 130' INT

  for step in "$@"; do
    index=$((index + 1))
    label="${step%%|*}"
    function_name="${step##*|}"

    if ! ask "[$index/$total] ${label}할까요?"; then
      echo "  → 건너뜀"
      skipped_labels+=("$label")
      continue
    fi

    if "$function_name"; then
      printf '  \033[32m✓ %s 완료\033[0m\n' "$label"
      completed_labels+=("$label")
    else
      print_error "$label 실패"
      failed_labels+=("$label")
    fi
  done

  echo
  echo "===== 결과 ====="
  print_group "완료:" "${completed_labels[@]}"
  print_group "건너뜀:" "${skipped_labels[@]}"
  print_group "실패:" "${failed_labels[@]}"

  [ ${#failed_labels[@]} -eq 0 ]
}

# ── 설치·설정 항목 ──

require_command() {
  command -v "$1" >/dev/null 2>&1 && return 0
  print_error "$1 이(가) 없습니다. $2"
  return 1
}

# 받은 스크립트가 비어 있으면(다운로드 실패) 실행하지 않는다. curl | bash 는 이 실패를 삼킨다.
run_remote_script() {
  local url="$1" interpreter="${2:-/bin/bash}" script
  script="$(curl -fsSL "$url")" || { print_error "다운로드 실패: $url"; return 1; }
  "$interpreter" -c "$script" < /dev/tty
}

# releases/latest 리다이렉트로 최신 태그를 얻는다. GitHub API 호출 제한을 피하려고 API를 쓰지 않는다.
find_latest_github_tag() {
  local release_url
  release_url="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$1/releases/latest")" || return 1
  echo "${release_url##*/}"
}

load_homebrew_environment() {
  local brew_path
  for brew_path in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [ -x "$brew_path" ]; then
      eval "$("$brew_path" shellenv)"
      return 0
    fi
  done
  return 1
}

load_nvm() {
  export NVM_DIR="$HOME/.nvm"
  [ -s "$NVM_DIR/nvm.sh" ] || return 1
  . "$NVM_DIR/nvm.sh"
}

load_sdkman() {
  export SDKMAN_DIR="$HOME/.sdkman"
  [ -s "$SDKMAN_DIR/bin/sdkman-init.sh" ] || return 1
  . "$SDKMAN_DIR/bin/sdkman-init.sh"
}

# nvm은 전역 npm 패키지를 Node 버전별로 따로 둔다. 여기 등록해 두면 nvm install 로 새 Node를 받을 때 같이 설치된다.
register_default_package() {
  local package_list="$NVM_DIR/default-packages"
  [ -d "$NVM_DIR" ] || return 0
  grep -qxF "$1" "$package_list" 2>/dev/null || echo "$1" >> "$package_list"
}

# 셸 시작 파일에 넣는 개발 도구 등록 코드. zsh·bash 공용이고, 설치돼 있는 도구만 불러온다.
print_development_tools_block() {
  cat <<'EOF'
# >>> 개발 도구 등록 (install.sh) >>>
# 설치돼 있는 도구만 불러온다. 없는 도구는 건너뛴다.
if [ -x /opt/homebrew/bin/brew ]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
elif [ -x /usr/local/bin/brew ]; then
  eval "$(/usr/local/bin/brew shellenv)"
fi
export PATH="$HOME/.local/bin:$PATH"                                            # uv
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"                                 # nvm, node, claude, codex
[ -s "$NVM_DIR/bash_completion" ] && . "$NVM_DIR/bash_completion"               # nvm 자동 완성
export SDKMAN_DIR="$HOME/.sdkman"
[ -s "$SDKMAN_DIR/bin/sdkman-init.sh" ] && . "$SDKMAN_DIR/bin/sdkman-init.sh"   # sdk, java (맨 끝에 둔다)
# <<< 개발 도구 등록 (install.sh) <<<
EOF
}

print_bashrc_loader_block() {
  cat <<'EOF'
# >>> .bashrc 불러오기 (install.sh) >>>
# 로그인 bash 는 .bashrc 를 읽지 않으므로 여기서 불러온다.
[ -f "$HOME/.bashrc" ] && . "$HOME/.bashrc"
# <<< .bashrc 불러오기 (install.sh) <<<
EOF
}

# 블록 첫 줄(시작 표시)이 파일에 없을 때만 파일 끝에 붙인다. 다시 실행해도 한 번만 들어간다.
append_block_once() {
  local file="$1" block="$2"
  grep -qxF "${block%%$'\n'*}" "$file" 2>/dev/null && return 0
  printf '\n%s\n' "$block" >> "$file"
}

# 셸 시작 파일 6개를 만들고(이미 있으면 내용은 그대로 둔다) 개발 도구 등록 코드를 넣는다.
# 새 macOS에는 이 파일들이 하나도 없어서, 셸 시작 파일을 찾는 설치 스크립트(nvm 등)가 실패한다.
#   zsh : 터미널을 열면 .zshrc 를 읽는다.
#   bash: 로그인 셸은 .bash_profile → .bashrc, 그 밖에는 .bashrc 를 읽는다.
#   .zshenv·.zprofile·.profile 은 만들기만 한다. .zshenv 는 모든 zsh 실행(스크립트 포함)마다 읽혀서
#   nvm 같은 무거운 로드를 넣으면 전부 느려진다.
# nvm·SDKMAN·uv 설치 스크립트는 셸 시작 파일을 건드리지 않게 실행하고, 등록은 여기서만 한다.
prepare_shell_startup_files() {
  local file
  for file in .zshenv .zprofile .zshrc .bash_profile .bashrc .profile; do
    [ -e "$HOME/$file" ] || touch "$HOME/$file" || return 1
  done
  append_block_once "$HOME/.zshrc" "$(print_development_tools_block)" || return 1
  append_block_once "$HOME/.bashrc" "$(print_development_tools_block)" || return 1
  append_block_once "$HOME/.bash_profile" "$(print_bashrc_loader_block)"
}

install_homebrew() {
  prepare_shell_startup_files || return 1
  if command -v brew >/dev/null 2>&1; then
    echo "  이미 설치됨: $(brew --prefix)"
    return 0
  fi
  run_remote_script "https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh" || return 1
  load_homebrew_environment
}

install_git() {
  require_command brew "Homebrew를 먼저 설치하세요." || return 1
  # 설치 전 자동 brew update 가 느린 주원인이라 끈다.
  HOMEBREW_NO_AUTO_UPDATE=1 brew install git || return 1
  hash -r
  git --version
}

install_nvm() {
  # nvm 설치 스크립트는 git clone 을 쓴다. CLT가 없으면 /usr/bin/git 이 설치 팝업만 띄우고 실패한다.
  if ! xcode-select -p >/dev/null 2>&1; then
    print_error "Xcode Command Line Tools가 없습니다. Homebrew를 설치하거나 xcode-select --install 후 다시 실행하세요."
    return 1
  fi
  prepare_shell_startup_files || return 1
  local tag
  tag="$(find_latest_github_tag nvm-sh/nvm)" || return 1
  echo "  nvm $tag"
  # PROFILE=/dev/null: nvm 설치 스크립트가 셸 시작 파일을 건드리지 않는다(등록은 prepare_shell_startup_files 가 한다).
  PROFILE=/dev/null run_remote_script "https://raw.githubusercontent.com/nvm-sh/nvm/$tag/install.sh" || return 1
  load_nvm
}

install_node() {
  require_command nvm "nvm을 먼저 설치하세요." || return 1
  nvm install node || return 1
  nvm alias default node
}

install_claude_code() {
  require_command npm "Node.js를 먼저 설치하세요." || return 1
  npm install -g @anthropic-ai/claude-code || return 1
  register_default_package @anthropic-ai/claude-code
  claude --version
}

install_codex() {
  require_command npm "Node.js를 먼저 설치하세요." || return 1
  npm install -g @openai/codex || return 1
  register_default_package @openai/codex
  # npm은 플랫폼 바이너리(optional 의존성) 설치 실패를 조용히 넘긴다. 실제로 실행되는지 확인한다.
  codex --version
}

install_github_cli() {
  local tag package_file
  tag="$(find_latest_github_tag cli/cli)" || return 1
  package_file="$(mktemp -d)/gh.pkg"
  echo "  gh $tag 내려받는 중"
  curl -fsSL -o "$package_file" "https://github.com/cli/cli/releases/download/$tag/gh_${tag#v}_macOS_universal.pkg" || return 1
  echo "  pkg 설치에 관리자 암호가 필요합니다."
  sudo installer -pkg "$package_file" -target / || return 1
  rm -f "$package_file"
  hash -r
  gh --version
}

install_uv() {
  prepare_shell_startup_files || return 1
  # UV_NO_MODIFY_PATH=1: uv 설치 스크립트가 셸 시작 파일을 건드리지 않는다.
  UV_NO_MODIFY_PATH=1 run_remote_script "https://astral.sh/uv/install.sh" /bin/sh || return 1
  export PATH="$HOME/.local/bin:$PATH"
  uv --version
}

install_sdkman() {
  prepare_shell_startup_files || return 1
  # 설치 스크립트는 기존 설치가 있으면 실패로 끝난다.
  if [ -d "$HOME/.sdkman" ]; then
    echo "  이미 설치됨: $HOME/.sdkman"
    return 0
  fi
  # rcupdate=false: 셸 시작 파일을 고치는 부분이 빠진 설치 스크립트를 받는다.
  run_remote_script "https://get.sdkman.io?rcupdate=false" || return 1
  load_sdkman
}

# 최신 LTS 번호는 Temurin 배포처(Adoptium) API로 판정하고, 설치 식별자(예: 25.0.5.1+2-tem)는 SDKMAN 목록에서 고른다.
# sdk list java 는 페이저로 출력해서 스크립트로 읽기 어렵다. 같은 목록을 주는 SDKMAN API를 직접 읽는다.
# 기본 JDK가 없으면 SDKMAN이 묻지 않고 기본으로 지정하고, 이미 있으면 바꿀지 Y/n 으로 묻는다.
install_lts_jdk() {
  require_command sdk "SDKMAN을 먼저 설치하세요." || return 1
  local lts_version identifier
  lts_version="$(curl -fsSL "https://api.adoptium.net/v3/info/available_releases" \
    | tr -d ' \n' | grep -o '"most_recent_lts":[0-9]*' | cut -d: -f2)"
  if [ -z "$lts_version" ]; then
    print_error "최신 LTS 버전을 알아내지 못했습니다."
    return 1
  fi
  identifier="$(curl -fsSL "https://api.sdkman.io/2/candidates/java/$(cat "$SDKMAN_DIR/var/platform")/versions/list?current=&installed=" \
    | awk -F'|' '{ gsub(/ /, "", $NF); print $NF }' | grep -E "^${lts_version}\.[0-9.+]*-tem$" | head -1)"
  if [ -z "$identifier" ]; then
    print_error "SDKMAN 목록에서 Temurin $lts_version 을 찾지 못했습니다."
    return 1
  fi
  echo "  최신 LTS: JDK $lts_version → $identifier"
  sdk install java "$identifier" || return 1
  java -version
}

# docker CLI(클라이언트)와 compose 플러그인만 넣는다. 엔진이 없으니 컨테이너는 원격 Docker(docker context, DOCKER_HOST)에서 돈다.
# CLI는 Docker 공식 static 바이너리 목록의 최신 버전, compose는 GitHub 최신 릴리스. 다시 돌리면 최신으로 덮어쓴다.
install_docker_cli() {
  local architecture docker_version compose_tag work_directory
  case "$(uname -m)" in
    arm64) architecture=aarch64 ;;
    *)     architecture=x86_64 ;;
  esac
  docker_version="$(curl -fsSL "https://download.docker.com/mac/static/stable/$architecture/" \
    | grep -oE 'docker-[0-9][0-9.]*\.tgz' | sed -E 's/^docker-(.*)\.tgz$/\1/' | sort -V | tail -1)"
  if [ -z "$docker_version" ]; then
    print_error "Docker CLI 최신 버전을 알아내지 못했습니다."
    return 1
  fi
  compose_tag="$(find_latest_github_tag docker/compose)" || return 1
  work_directory="$(mktemp -d)"
  echo "  docker $docker_version, compose $compose_tag 내려받는 중"
  curl -fsSL -o "$work_directory/docker.tgz" "https://download.docker.com/mac/static/stable/$architecture/docker-$docker_version.tgz" || return 1
  tar -xzf "$work_directory/docker.tgz" -C "$work_directory" || return 1
  curl -fsSL -o "$work_directory/docker-compose" "https://github.com/docker/compose/releases/download/$compose_tag/docker-compose-darwin-$architecture" || return 1
  # /usr/local/bin 은 macOS 기본 PATH(/etc/paths)에 있어서 셸 설정을 건드리지 않아도 된다. 새 Apple Silicon 맥에는 폴더가 없을 수 있다.
  echo "  /usr/local/bin 에 넣으려면 관리자 암호가 필요합니다."
  sudo mkdir -p /usr/local/bin || return 1
  sudo install -m 755 "$work_directory/docker/docker" /usr/local/bin/docker || return 1
  # docker CLI가 기본으로 찾는 사용자 플러그인 폴더
  mkdir -p "$HOME/.docker/cli-plugins"
  install -m 755 "$work_directory/docker-compose" "$HOME/.docker/cli-plugins/docker-compose" || return 1
  rm -rf "$work_directory"
  hash -r
  docker --version && docker compose version
}

# 이전 맥의 init 스크립트에 있던 전원 설정.
#   standby 0      : 잠든 지 오래되면 메모리를 디스크에 쓰고 전원을 끄는 대기(standby) 모드를 끈다.
#   tcpkeepalive 1 : 잠든 동안에도 TCP 연결을 유지한다. (pmset 설명서엔 없고 pmset -g 에만 보이는 설정)
#   -c sleep 0     : 전원 어댑터에 연결돼 있으면 시스템이 스스로 잠들지 않는다. 배터리일 때는 그대로.
configure_power_settings() {
  echo "  설정 변경에 관리자 암호가 필요합니다."
  sudo pmset -a standby 0 || return 1
  sudo pmset -a tcpkeepalive 1 || return 1
  sudo pmset -c sleep 0 || return 1
  # 전원별 설정을 다시 읽어 확인한다. standby·tcpkeepalive 는 모든 전원, sleep 은 AC Power 에서.
  pmset -g custom | awk '
    /Power:$/                                 { section = $0; next }
    $1 == "standby"      && $2 != 0           { is_failed = 1 }
    $1 == "tcpkeepalive" && $2 != 1           { is_failed = 1 }
    section == "AC Power:" && $1 == "sleep"   { has_no_sleep_on_ac = ($2 == 0) }
    END { exit (is_failed || !has_no_sleep_on_ac) }'
}

# 덮개를 닫아도 시스템이 잠들지 않아 네트워크가 유지된다. 전원 종류를 가리지 않는 시스템 전체 설정이라
# 배터리 상태로 덮어 가방에 넣어도 켜진 채로 있다. 되돌리기: sudo pmset -a disablesleep 0
configure_keep_awake_on_lid_close() {
  echo "  설정 변경에 관리자 암호가 필요합니다."
  sudo pmset -a disablesleep 1 || return 1
  pmset -g | grep -q 'SleepDisabled[[:space:]]*1'
}

# "라벨|함수". 질문은 "<라벨>할까요?" 로 만든다.
# SDKMAN은 ~/.zshrc 맨 끝에 있어야 해서 셸 설정을 건드리는 항목 중 마지막에 둔다.
steps=(
  "Homebrew (Xcode Command Line Tools 포함) 설치|install_homebrew"
  "git (Homebrew 최신) 설치|install_git"
  "nvm (최신) 설치|install_nvm"
  "Node.js (최신) 설치|install_node"
  "Claude Code CLI (npm) 설치|install_claude_code"
  "Codex CLI (npm) 설치|install_codex"
  "GitHub CLI (공식 pkg) 설치|install_github_cli"
  "uv (Python) 설치|install_uv"
  "SDKMAN (JDK 버전 관리) 설치|install_sdkman"
  "JDK 최신 LTS (Temurin, SDKMAN) 설치|install_lts_jdk"
  "Docker CLI + docker compose (최신, 엔진 제외) 설치|install_docker_cli"
  "전원 연결 중 잠자기 안 함·standby 끔·TCP 연결 유지 설정|configure_power_settings"
  "덮개를 닫아도 잠들지 않게(인터넷 유지) 설정|configure_keep_awake_on_lid_close"
)

main() {
  load_homebrew_environment
  load_nvm
  load_sdkman

  run_steps "${steps[@]}"
  local steps_result=$?

  cat <<'EOF'

새 터미널을 열어야 PATH가 반영됩니다(지금 창은 exec zsh -l).
다음은 직접:
  gh auth login
  claude                        # 첫 실행 때 로그인
  codex                         # 첫 실행 때 로그인
덮개 잠자기 설정 되돌리기: sudo pmset -a disablesleep 0
EOF

  exit "$steps_result"
}

# curl ... | bash 로 실행하면 스크립트가 표준입력으로 들어온다.
# 끝까지 받은 뒤에만 실행되도록 마지막 줄에서 main 을 부르고, 중간에 표준입력을 읽는 프로그램
# (예: 이미 JDK가 있을 때 sdk install 의 질문)이 스크립트 내용 대신 터미널을 읽도록 표준입력을 터미널로 바꾼다.
main "$@" < /dev/tty
