#!/bin/bash
#
# macOS 초기 개발 환경 설치
#
# 사용법: bash install.sh
# 처음에 체크박스 목록에서 실행할 항목을 고른다(처음엔 모두 선택). ↑↓ 이동, Space 선택/해제, a 전체, Enter 실행.
# 고른 뒤에는 묻지 않고 끝까지 실행한다. 관리자 암호만 처음 필요할 때 한 번 묻는다.
# 다시 돌려도 된다. Homebrew·SDKMAN은 이미 있으면 건너뛰고, 나머지는 최신 버전으로 덮어쓴다.

# ── 항목 고르기·실행·결과 요약 ──
# 체크박스 목록에서 실행할 항목을 한 번에 고른 뒤, 고른 항목을 묻지 않고 차례로 실행하고 결과를 요약한다.
# settings.sh 에도 같은 코드가 있으니 고칠 때 둘 다 고친다.

print_error() {
  printf '  \033[31m✗ %s\033[0m\n' "$1" >&2
}

print_group() {
  local title="$1"
  shift
  [ $# -eq 0 ] && return
  echo "$title"
  printf '  - %s\n' "$@"
}

set_all_selected() {
  local index
  for ((index = 0; index < ${#is_selected[@]}; index++)); do
    is_selected[index]=$1
  done
}

# 대체 화면(vim·less 처럼 원래 화면을 가리는 화면)에 매번 처음부터 다시 그린다. 긴 줄이 접혀도 어긋나지 않는다.
draw_checklist() {
  local index mark
  printf '\033[H\033[J'
  printf '\033[1m실행할 항목을 고르세요\033[0m\n'
  printf '↑↓ 이동   Space 선택/해제   a 전체 선택/해제   Enter 실행   q·ESC 종료\n\n'
  for ((index = 0; index < ${#checklist_labels[@]}; index++)); do
    mark="[ ]"
    [ "${is_selected[index]}" = 1 ] && mark="[x]"
    if [ "$index" -eq "$cursor_index" ]; then
      printf '\033[7m> %s %2d. %s\033[0m\n' "$mark" $((index + 1)) "${checklist_labels[index]}"
    else
      printf '  %s %2d. %s\n' "$mark" $((index + 1)) "${checklist_labels[index]}"
    fi
  done
}

leave_checklist_screen() {
  printf '\033[?25h\033[?1049l'
  stty echo icanon < /dev/tty 2>/dev/null
}

# 인자: "라벨|함수" 목록. 처음엔 모두 선택돼 있다. 고른 결과는 is_selected 배열(1 = 선택)에 남는다.
select_steps() {
  local step key rest total=$#
  checklist_labels=()
  is_selected=()
  cursor_index=0
  for step in "$@"; do
    checklist_labels+=("${step%%|*}")
    is_selected+=(1)
  done

  # 고르는 중 Ctrl+C로 끝나도 원래 화면·커서·터미널 echo를 되돌린다(bash 3.2는 read -s 가 꺼 둔 echo를 되돌리지 않는다).
  trap 'leave_checklist_screen; exit 130' INT
  printf '\033[?1049h\033[?25l'
  while true; do
    draw_checklist
    if ! IFS= read -rsn1 key < /dev/tty; then
      leave_checklist_screen
      print_error "터미널 입력을 읽을 수 없습니다."
      exit 1
    fi
    # 방향키는 ESC [ A 처럼 3바이트로 온다. ESC만 누르면 1초 기다린 뒤 종료로 본다.
    # bash 3.2 의 read -n 은 바이트 단위라, 한글 입력 상태의 ㅁ·ㅂ(3바이트)은 나머지 2바이트를 더 읽는다.
    case "$key" in
      $'\e')   IFS= read -rsn2 -t 1 rest < /dev/tty; key="$key$rest" ;;
      $'\xe3') IFS= read -rsn2 rest < /dev/tty; key="$key$rest" ;;
    esac
    case "$key" in
      $'\e[A'|$'\eOA') cursor_index=$(( (cursor_index + total - 1) % total )) ;;
      $'\e[B'|$'\eOB') cursor_index=$(( (cursor_index + 1) % total )) ;;
      " ")             is_selected[cursor_index]=$(( 1 - is_selected[cursor_index] )) ;;
      a|ㅁ)
        case " ${is_selected[*]} " in
          *" 0 "*) set_all_selected 1 ;;
          *)       set_all_selected 0 ;;
        esac ;;
      q|ㅂ|$'\e')      set_all_selected 0; break ;;
      "")              break ;;
    esac
  done
  leave_checklist_screen
  trap - INT
}

# 인자: "라벨|함수" 목록. 먼저 실행할 항목을 모두 고르고, 고른 항목은 묻지 않고 차례로 실행한다.
# 실패한 항목이 하나라도 있으면 1을 돌려준다.
run_steps() {
  local index=0 run_number=0 selected_count=0 step label function_name
  local completed_labels=() skipped_labels=() failed_labels=()

  select_steps "$@"
  for step in "${is_selected[@]}"; do
    [ "$step" = 1 ] && selected_count=$((selected_count + 1))
  done
  if [ "$selected_count" -eq 0 ]; then
    echo "고른 항목이 없어 아무것도 실행하지 않았습니다."
    exit 0
  fi

  for step in "$@"; do
    label="${step%%|*}"
    function_name="${step##*|}"
    if [ "${is_selected[index]}" = 1 ]; then
      run_number=$((run_number + 1))
      printf '\n\033[1m[%d/%d] %s\033[0m\n' "$run_number" "$selected_count" "$label"
      if "$function_name"; then
        printf '  \033[32m✓ %s 완료\033[0m\n' "$label"
        completed_labels+=("$label")
      else
        print_error "$label 실패"
        failed_labels+=("$label")
      fi
    else
      skipped_labels+=("$label")
    fi
    index=$((index + 1))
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
# 인자: 주소, 실행할 셸(기본 /bin/bash), 그 뒤는 설치 스크립트에 넘길 인자.
run_remote_script() {
  local url="$1" interpreter="${2:-/bin/bash}" script
  shift
  [ $# -gt 0 ] && shift
  script="$(curl -fsSL "$url")" || { print_error "다운로드 실패: $url"; return 1; }
  "$interpreter" -c "$script" "$interpreter" "$@"
}

# 처음 sudo 가 필요할 때 한 번만 암호를 묻는다. sudo 인증은 5분이면 풀리므로 스크립트가 끝날 때까지 1분마다 연장한다.
ensure_admin_password() {
  [ "$has_admin_session" = true ] && return 0
  echo "  관리자 암호가 필요합니다. (이번 실행에서 한 번만 묻습니다)"
  sudo -v || return 1
  has_admin_session=true
  # 입출력을 끊어 둔다. 물려받으면 bash install.sh | tee 처럼 파이프로 받을 때 끝난 뒤에도 최대 1분 기다린다.
  while kill -0 "$$" 2>/dev/null; do
    sudo -n -v
    sleep 60
  done < /dev/null > /dev/null 2>&1 &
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

load_pnpm() {
  export PNPM_HOME="$HOME/Library/pnpm"
  export PATH="$PNPM_HOME/bin:$PATH"
}

load_rust() {
  [ -s "$HOME/.cargo/env" ] || return 1
  . "$HOME/.cargo/env"
}

load_sdkman() {
  export SDKMAN_DIR="$HOME/.sdkman"
  [ -s "$SDKMAN_DIR/bin/sdkman-init.sh" ] || return 1
  . "$SDKMAN_DIR/bin/sdkman-init.sh"
}

# 예전 install.sh 는 claude·codex 를 npm 으로 설치했다. nvm 은 전역 npm 패키지를 Node 버전 폴더에 두므로
# Node 를 바꾸면 사라지고, 남겨 두면 셸 시작 때 nvm 경로가 ~/.local/bin 보다 앞서 옛 npm 판이 먼저 실행된다.
# 그래서 설치된 모든 Node 버전에서 지우고, 새 Node 에 다시 깔리지 않게 default-packages 에서도 뺀다.
remove_npm_global_package() {
  local package="$1" node_bin_directory package_list="$NVM_DIR/default-packages"
  for node_bin_directory in "$NVM_DIR"/versions/node/*/bin; do
    [ -d "${node_bin_directory%/bin}/lib/node_modules/$package" ] || continue
    echo "  예전 npm 설치 제거: $package (${node_bin_directory%/bin})"
    # 그 버전의 npm·node 로 실행해야 그 버전 폴더에서 지운다.
    PATH="$node_bin_directory:$PATH" npm uninstall -g "$package" || return 1
  done
  if grep -qxF "$package" "$package_list" 2>/dev/null; then
    grep -vxF "$package" "$package_list" > "$package_list.tmp"
    mv "$package_list.tmp" "$package_list"
  fi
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
export PATH="$HOME/.local/bin:$PATH"                                            # uv, claude, codex
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"                                 # nvm, node
[ -s "$NVM_DIR/bash_completion" ] && . "$NVM_DIR/bash_completion"               # nvm 자동 완성
export SDKMAN_DIR="$HOME/.sdkman"
[ -s "$SDKMAN_DIR/bin/sdkman-init.sh" ] && . "$SDKMAN_DIR/bin/sdkman-init.sh"   # sdk, java (맨 끝에 둔다)
# <<< 개발 도구 등록 (install.sh) <<<
EOF
}

# pnpm·Rust 는 개발 도구 등록 블록보다 나중에 추가돼서 도구마다 따로 붙인다(이미 등록 블록이 있는 맥에도 들어가도록).
# 등록 블록 뒤에 오므로 pnpm 전역 명령(pnpm, tsc)이 nvm 의 Node 버전 폴더보다 PATH 앞에 온다.
print_pnpm_block() {
  cat <<'EOF'
# >>> pnpm 등록 (install.sh) >>>
export PNPM_HOME="$HOME/Library/pnpm"
export PATH="$PNPM_HOME/bin:$PATH"                                              # pnpm, pnpm 전역 명령(tsc)
# <<< pnpm 등록 (install.sh) <<<
EOF
}

print_rust_block() {
  cat <<'EOF'
# >>> Rust 등록 (install.sh) >>>
[ -s "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"                               # rustup, cargo, rustc
# <<< Rust 등록 (install.sh) <<<
EOF
}

# go 명령 자체는 Go 설치 파일이 /etc/paths.d/go 로 PATH 에 넣는다. 여기서는 go install 로 설치한 명령 폴더만 넣는다.
print_go_block() {
  cat <<'EOF'
# >>> Go 등록 (install.sh) >>>
export PATH="$PATH:$HOME/go/bin"                                                # go install 로 설치한 명령
# <<< Go 등록 (install.sh) <<<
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
  ensure_admin_password || return 1
  # NONINTERACTIVE=1: "Press RETURN" 확인 없이 설치한다. 대신 sudo 인증이 미리 돼 있어야 한다.
  NONINTERACTIVE=1 run_remote_script "https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh" || return 1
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

# claude·codex 는 공식 설치 스크립트로 단독 실행 파일을 ~/.local/bin 에 넣는다. Node 가 필요 없어서
# Node 버전을 바꾸거나 지워도 그대로 돌고, 둘 다 스스로 업데이트한다.
# 설치 스크립트는 ~/.local/bin 이 PATH 에 없으면 셸 시작 파일에 PATH 를 덧붙이므로, 먼저 PATH 에 넣어 둔다
# (셸 시작 파일 등록은 prepare_shell_startup_files 가 한다).
install_claude_code() {
  prepare_shell_startup_files || return 1
  remove_npm_global_package @anthropic-ai/claude-code || return 1
  export PATH="$HOME/.local/bin:$PATH"
  run_remote_script "https://claude.ai/install.sh" || return 1
  hash -r
  claude --version
}

install_codex() {
  prepare_shell_startup_files || return 1
  remove_npm_global_package @openai/codex || return 1
  export PATH="$HOME/.local/bin:$PATH"
  # CODEX_NON_INTERACTIVE=1: 설치 끝에 "Start Codex now?" 를 묻지 않는다.
  CODEX_NON_INTERACTIVE=1 run_remote_script "https://chatgpt.com/codex/install.sh" /bin/sh || return 1
  hash -r
  codex --version
}

# pnpm 은 Node 를 품은 단독 실행 파일이라 Node 없이 돌고, ~/Library/pnpm 에 설치된다.
# PNPM_NO_MODIFY_PATH=1: 설치 스크립트가 셸 시작 파일을 건드리지 않는다(등록은 print_pnpm_block).
install_pnpm() {
  prepare_shell_startup_files || return 1
  append_block_once "$HOME/.zshrc" "$(print_pnpm_block)" || return 1
  append_block_once "$HOME/.bashrc" "$(print_pnpm_block)" || return 1
  load_pnpm
  PNPM_NO_MODIFY_PATH=1 run_remote_script "https://get.pnpm.io/install.sh" /bin/sh || return 1
  hash -r
  pnpm --version
}

# TypeScript 는 pnpm 전역 패키지로 넣는다. nvm 의 Node 버전 폴더가 아니라 ~/Library/pnpm 에 들어가서
# Node 버전을 바꾸거나 지워도 남아 있다. tsc 는 실행할 때 PATH 의 node 를 쓰므로 어느 Node 버전이든 하나는 있어야 한다.
install_typescript() {
  require_command pnpm "pnpm을 먼저 설치하세요." || return 1
  require_command node "Node.js를 먼저 설치하세요. tsc 는 실행할 때 node 가 필요합니다." || return 1
  pnpm add -g typescript || return 1
  hash -r
  tsc --version
}

install_github_cli() {
  local tag package_file
  tag="$(find_latest_github_tag cli/cli)" || return 1
  package_file="$(mktemp -d)/gh.pkg"
  echo "  gh $tag 내려받는 중"
  curl -fsSL -o "$package_file" "https://github.com/cli/cli/releases/download/$tag/gh_${tag#v}_macOS_universal.pkg" || return 1
  ensure_admin_password || return 1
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

# uv 로 그때의 최신 정식 CPython(알파·RC 제외) 하나를 설치하고, python3 명령 하나만 ~/.local/bin 에 둔다
# (PATH 에서 macOS 기본 /usr/bin/python3 보다 앞). Python 은 LTS 가 따로 없고 마이너 버전마다 5년쯤 지원한다.
# 다시 돌리면 새 정식 버전으로 python3 를 바꾼다. 예전 버전은 지우지 않는다(그 버전으로 만든 가상 환경이 깨지지 않게).
install_python() {
  require_command uv "uv를 먼저 설치하세요." || return 1
  local latest_version
  latest_version="$(uv python list --only-downloads \
    | sed -nE 's/^cpython-([0-9]+\.[0-9]+)\.[0-9]+-macos-[^ ]*-none .*/\1/p' | sort -V | tail -1)"
  if [ -z "$latest_version" ]; then
    print_error "최신 Python 버전을 알아내지 못했습니다."
    return 1
  fi
  echo "  최신 정식 버전: Python $latest_version"
  # --default 는 python·python3·python3.N 을 만든다. 미리보기 기능이라 경고를 끄는 옵션을 같이 준다.
  uv python install --default --upgrade --preview-features python-install-default "$latest_version" || return 1
  rm -f "$HOME/.local/bin/python" "$HOME/.local/bin/python$latest_version"
  hash -r
  python3 --version
}

# rustup(공식 설치 스크립트)으로 최신 안정판 Rust 를 ~/.cargo·~/.rustup 에 설치한다. 이미 있으면 rustup update 로 올린다.
# -y: 묻지 않는다. --no-modify-path: 셸 시작 파일을 건드리지 않는다(등록은 print_rust_block).
# 컴파일할 때 링커로 Xcode Command Line Tools 의 cc 를 쓴다(1번 Homebrew 가 함께 설치).
install_rust() {
  prepare_shell_startup_files || return 1
  append_block_once "$HOME/.zshrc" "$(print_rust_block)" || return 1
  append_block_once "$HOME/.bashrc" "$(print_rust_block)" || return 1
  if command -v rustup >/dev/null 2>&1; then
    rustup update || return 1
  else
    run_remote_script "https://sh.rustup.rs" /bin/sh -y --no-modify-path || return 1
    load_rust || return 1
  fi
  rustc --version && cargo --version
}

# Go 공식 macOS 설치 파일(.pkg, Apple 공증). 설치 전에 이전 /usr/local/go 를 지우고 새로 넣으므로 다시 돌리면 최신으로 바뀐다.
# /etc/paths.d/go 로 /usr/local/go/bin 이 PATH 에 들어가서 새 터미널부터 셸 설정 없이 go 가 잡힌다.
install_go() {
  local version architecture package_file
  version="$(curl -fsSL 'https://go.dev/VERSION?m=text' | head -1)"
  case "$version" in
    go1.*) ;;
    *) print_error "Go 최신 버전을 알아내지 못했습니다."; return 1 ;;
  esac
  case "$(uname -m)" in
    arm64) architecture=arm64 ;;
    *)     architecture=amd64 ;;
  esac
  prepare_shell_startup_files || return 1
  append_block_once "$HOME/.zshrc" "$(print_go_block)" || return 1
  append_block_once "$HOME/.bashrc" "$(print_go_block)" || return 1
  package_file="$(mktemp -d)/go.pkg"
  echo "  $version 내려받는 중"
  curl -fsSL -o "$package_file" "https://go.dev/dl/$version.darwin-$architecture.pkg" || return 1
  ensure_admin_password || return 1
  sudo installer -pkg "$package_file" -target / || return 1
  rm -f "$package_file"
  export PATH="/usr/local/go/bin:$PATH"
  hash -r
  go version
}

install_sdkman() {
  prepare_shell_startup_files || return 1
  # 설치 스크립트는 기존 설치가 있으면 실패로 끝난다.
  if [ -d "$HOME/.sdkman" ]; then
    echo "  이미 설치됨: $HOME/.sdkman"
    return 0
  fi
  # rcupdate=false: 셸 시작 파일을 고치는 부분이 빠진 설치 스크립트를 받는다.
  # 설치 스크립트는 bash 로 실행되면 Bash 4 이상을 요구한다(macOS 기본 bash 는 3.2). zsh 로 실행하면 그 검사가 없다.
  # 설치된 sdk 명령은 bash 3.2 에서도 동작한다.
  run_remote_script "https://get.sdkman.io?rcupdate=false" /bin/zsh || return 1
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
  ensure_admin_password || return 1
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
  ensure_admin_password || return 1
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
  ensure_admin_password || return 1
  sudo pmset -a disablesleep 1 || return 1
  pmset -g | grep -q 'SleepDisabled[[:space:]]*1'
}

# "라벨|함수". 목록에 보이는 순서대로 실행한다.
steps=(
  "Homebrew (Xcode Command Line Tools 포함) 설치|install_homebrew"
  "git (Homebrew 최신) 설치|install_git"
  "nvm (최신) 설치|install_nvm"
  "Node.js (최신) 설치|install_node"
  "Claude Code CLI (공식 설치, Node 불필요) 설치|install_claude_code"
  "Codex CLI (공식 설치, Node 불필요) 설치|install_codex"
  "pnpm (공식 설치, Node 불필요) 설치|install_pnpm"
  "TypeScript (pnpm 전역, Node 버전 무관) 설치|install_typescript"
  "GitHub CLI (공식 pkg) 설치|install_github_cli"
  "uv (Python 패키지·프로젝트 관리) 설치|install_uv"
  "Python 최신 정식 버전 (uv, python3) 설치|install_python"
  "Rust (rustup, 최신 안정판) 설치|install_rust"
  "Go (공식 pkg, 최신) 설치|install_go"
  "SDKMAN (JDK 버전 관리) 설치|install_sdkman"
  "JDK 최신 LTS (Temurin, SDKMAN) 설치|install_lts_jdk"
  "Docker CLI + docker compose (최신, 엔진 제외) 설치|install_docker_cli"
  "전원 연결 중 잠자기 안 함·standby 끔·TCP 연결 유지 설정|configure_power_settings"
  "덮개를 닫아도 잠들지 않게(인터넷 유지) 설정|configure_keep_awake_on_lid_close"
)

main() {
  load_homebrew_environment
  load_nvm
  load_pnpm
  load_rust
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
# /dev/tty 가 아니라 실제 터미널 장치(예: /dev/ttys003)를 준다. macOS 의 /dev/tty 는 kqueue 로 감시할 수 없어서
# 입력을 그렇게 기다리는 프로그램(claude install)이 EINVAL 로 죽는다.
terminal_device="/dev/$(ps -p $$ -o tty= | awk '{ print $1 }')"
[ -c "$terminal_device" ] || terminal_device=/dev/tty
main "$@" < "$terminal_device"
