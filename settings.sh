#!/bin/bash
#
# 이전 맥에서 바꿔 둔 키보드 단축키·키보드 입력·스크린샷·Dock·Finder 설정을 새 맥에 그대로 옮긴다.
# 값은 2026-12-09 에 이전 맥(macOS 27)에서 읽어 옮겨 적은 것이다.
#
# 사용법: bash settings.sh
# 항목마다 [Y/n]으로 묻는다. Enter 또는 y = 적용, n / no / ESC = 건너뛰고 다음 항목.
# 단축키·스크린샷·Dock·Finder 는 바로 반영되고, 키 반복 속도·fn 키·🌐 키는 로그아웃 후 반영된다.

# ── 질문 받기·결과 요약 ──
# 항목마다 [Y/n]으로 묻고 실행한 뒤 결과를 요약한다. install.sh 에도 같은 코드가 있으니 고칠 때 둘 다 고친다.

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

# 시스템 설정 → 키보드 → 키보드 단축키 의 항목 하나를 쓴다.
# 키 = (문자 코드, 키 코드, 수정키 비트). 65535 는 "없음".
# 수정키 비트: ⇧ 131072, ⌃ 262144, ⌥ 524288, ⌘ 1048576, fn 8388608 (방향키·F 키에는 키패드 비트 2097152 도 붙는다)
set_hotkey() {
  local identifier="$1" enabled="$2" character="$3" keycode="$4" modifiers="$5"
  defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add "$identifier" \
    "<dict><key>enabled</key><$enabled/><key>value</key><dict><key>parameters</key><array><integer>$character</integer><integer>$keycode</integer><integer>$modifiers</integer></array><key>type</key><string>standard</string></dict></dict>"
}

# 키 조합 없이 꺼짐 상태만 저장된 항목
disable_hotkey() {
  local identifier
  for identifier in "$@"; do
    defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add "$identifier" "<dict><key>enabled</key><false/></dict>" || return 1
  done
}

# 바꾼 범주만 마지막에 다시 읽게 한다.
has_hotkey_changes=false
has_screenshot_changes=false
has_dock_changes=false
has_finder_changes=false

apply_input_source_hotkeys() {
  has_hotkey_changes=true
  set_hotkey 60  true  32    49    131072   || return 1  # 이전 입력 소스 선택: ⇧Space   기본 ⌃Space
  set_hotkey 61  false 32    49    786432   || return 1  # 입력 메뉴에서 다음 소스 선택: ⌃⌥Space (꺼짐)   기본 ⌃⌥Space
  # 한영 전환 단축키는 한국어 입력 소스가 있어야 쓸모가 있다. 입력 소스 목록은 macOS 입력기가 직접 관리해서
  # defaults 로 넣으면 바로 반영되지 않을 수 있으므로, 여기서는 있는지만 확인한다.
  if ! defaults read com.apple.HIToolbox AppleEnabledInputSources 2>/dev/null | grep -q '2SetKorean'; then
    echo "  한국어 두벌식 입력 소스가 없습니다. 시스템 설정 → 키보드 → 입력 소스 → 편집 에서 추가하세요."
  fi
}

apply_screenshot_hotkeys() {
  has_hotkey_changes=true
  set_hotkey 28  false 51    20    1179648  || return 1  # 화면 → 파일: ⇧⌘3 (꺼짐)   기본 ⇧⌘3
  set_hotkey 29  false 51    20    1441792  || return 1  # 화면 → 클립보드: ⌃⇧⌘3 (꺼짐)   기본 ⌃⇧⌘3
  set_hotkey 30  true  118   9     917504   || return 1  # 선택 영역 → 파일: ⌃⌥⇧V   기본 ⇧⌘4
  set_hotkey 31  true  99    8     917504   || return 1  # 선택 영역 → 클립보드: ⌃⌥⇧C   기본 ⌃⇧⌘4
  set_hotkey 184 true  120   7     917504   || return 1  # 스크린샷 및 기록 옵션: ⌃⌥⇧X   기본 ⇧⌘5
}

apply_spotlight_hotkeys() {
  has_hotkey_changes=true
  set_hotkey 64  true  32    49    524288   || return 1  # Spotlight 검색: ⌥Space   기본 ⌘Space
  set_hotkey 65  false 32    49    524288   || return 1  # Finder 검색 윈도우: ⌥Space (꺼짐)   기본 ⌥⌘Space
}

apply_mission_control_hotkeys() {
  has_hotkey_changes=true
  set_hotkey 32  true  65535 126   11534336 || return 1  # Mission Control: ⌘↑   기본 ⌃↑
  set_hotkey 33  true  65535 125   11534336 || return 1  # 응용 프로그램 윈도우: ⌘↓   기본 ⌃↓
  set_hotkey 34  true  65535 126   11665408 || return 1  # Mission Control (느리게): ⇧⌘↑
  set_hotkey 35  true  65535 125   11665408 || return 1  # 응용 프로그램 윈도우 (느리게): ⇧⌘↓
  set_hotkey 36  true  100   2     1048576  || return 1  # 데스크탑 보기: ⌘D   기본 F11
  set_hotkey 37  true  100   2     1179648  || return 1  # 데스크탑 보기 (느리게): ⇧⌘D
  set_hotkey 79  true  65535 123   11534336 || return 1  # 왼쪽 Space로 이동: ⌘←   기본 ⌃←
  set_hotkey 80  true  65535 123   11665408 || return 1  # 왼쪽 Space로 이동 (느리게): ⇧⌘←
  set_hotkey 81  true  65535 124   11534336 || return 1  # 오른쪽 Space로 이동: ⌘→   기본 ⌃→
  set_hotkey 82  true  65535 124   11665408 || return 1  # 오른쪽 Space로 이동 (느리게): ⇧⌘→
  set_hotkey 118 false 49    18    1048576  || return 1  # 데스크탑 1로 전환: ⌘1 (꺼짐)
}

apply_disabled_hotkeys() {
  has_hotkey_changes=true
  set_hotkey 7   false 65535 120   8650752  || return 1  # 키보드 탐색: 메뉴 막대: ⌃F2 (꺼짐)
  set_hotkey 8   false 65535 99    8650752  || return 1  # 키보드 탐색: Dock: ⌃F3 (꺼짐)
  set_hotkey 9   false 65535 118   8650752  || return 1  # 키보드 탐색: 활성 윈도우: ⌃F4 (꺼짐)
  set_hotkey 10  false 65535 96    8650752  || return 1  # 키보드 탐색: 윈도우 툴바: ⌃F5 (꺼짐)
  set_hotkey 11  false 65535 97    8650752  || return 1  # 키보드 탐색: 플로팅 윈도우: ⌃F6 (꺼짐)
  set_hotkey 12  false 65535 122   8650752  || return 1  # 키보드 탐색 켜기/끄기: ⌃F1 (꺼짐)
  set_hotkey 13  false 65535 98    8650752  || return 1  # 키보드 탐색: Tab 이동 방식: ⌃F7 (꺼짐)
  set_hotkey 27  false 96    50    1048576  || return 1  # 다음 윈도우로 이동: ⌘` (꺼짐)
  set_hotkey 57  false 65535 100   8650752  || return 1  # 키보드 탐색: 상태 메뉴: ⌃F8 (꺼짐)
  set_hotkey 59  false 65535 96    9437184  || return 1  # VoiceOver 켜기/끄기: ⌘F5 (꺼짐)
  set_hotkey 159 false 65535 36    262144   || return 1  # 이름 확인 못 함: ⌃Return (꺼짐)
  set_hotkey 162 false 65535 96    9961472  || return 1  # 손쉬운 사용 제어: ⌥⌘F5 (꺼짐)
  set_hotkey 164 false 65535 65535 0        || return 1  # 이름 확인 못 함: 키 없음 (꺼짐)
  set_hotkey 175 false 65535 65535 0        || return 1  # 이름 확인 못 함: 키 없음 (꺼짐)
  set_hotkey 190 false 113   12    8388608  || return 1  # 빠른 메모: fnQ (꺼짐)
  set_hotkey 222 false 65535 65535 0        || return 1  # 이름 확인 못 함: 키 없음 (꺼짐)
  set_hotkey 223 false 65535 65535 0        || return 1  # 이름 확인 못 함: 키 없음 (꺼짐)
  set_hotkey 224 false 65535 65535 0        || return 1  # 이름 확인 못 함: 키 없음 (꺼짐)
  set_hotkey 225 false 65535 65535 0        || return 1  # 이름 확인 못 함: 키 없음 (꺼짐)
  set_hotkey 226 false 65535 65535 0        || return 1  # 이름 확인 못 함: 키 없음 (꺼짐)
  set_hotkey 227 false 65535 65535 0        || return 1  # 이름 확인 못 함: 키 없음 (꺼짐)
  set_hotkey 228 false 65535 65535 0        || return 1  # 이름 확인 못 함: 키 없음 (꺼짐)
  set_hotkey 229 false 65535 65535 0        || return 1  # 이름 확인 못 함: 키 없음 (꺼짐)
  set_hotkey 230 false 65535 65535 0        || return 1  # 이름 확인 못 함: 키 없음 (꺼짐)
  set_hotkey 231 false 65535 65535 0        || return 1  # 이름 확인 못 함: 키 없음 (꺼짐)
  set_hotkey 232 false 65535 65535 0        || return 1  # 이름 확인 못 함: 키 없음 (꺼짐)
  # 손쉬운 사용(확대/축소·색상 반전·대비) 단축키: 키 조합 없이 꺼짐 상태만 저장돼 있음
  disable_hotkey 15 16 17 18 19 20 21 22 23 24 25 26
}

# 두 값 모두 시스템 설정이 실수(real)로 저장하므로 같은 형식으로 쓴다.
apply_key_repeat() {
  defaults write -g KeyRepeat -float 2 || return 1           # 키 반복 속도 (작을수록 빠름)
  defaults write -g InitialKeyRepeat -float 15 || return 1   # 반복 시작까지 지연 (작을수록 짧음)
  echo "  로그아웃 후 반영됩니다."
}

apply_standard_function_keys() {
  defaults write -g com.apple.keyboard.fnState -bool true || return 1
  echo "  로그아웃 후 반영됩니다."
}

apply_globe_key() {
  defaults write com.apple.HIToolbox AppleFnUsageType -int 2 || return 1   # 0 동작 안 함, 1 입력 소스 변경, 2 이모티콘 및 기호, 3 받아쓰기
  echo "  로그아웃 후 반영됩니다."
}

apply_text_autocorrection_off() {
  defaults write -g NSAutomaticCapitalizationEnabled -bool false || return 1       # 자동으로 문장 첫 글자 대문자
  defaults write -g NSAutomaticPeriodSubstitutionEnabled -bool false || return 1   # 스페이스 두 번으로 마침표
  defaults write -g NSAutomaticSpellingCorrectionEnabled -bool false               # 맞춤법 자동 수정
}

apply_screenshot_saving() {
  has_screenshot_changes=true
  defaults write com.apple.screencapture target -string file || return 1
  defaults write com.apple.screencapture target-screenshot -string file || return 1
  defaults write com.apple.screencapture target-screenrecording -string file || return 1
  defaults write com.apple.screencapture location-last -string "~/Downloads"   # ⇧⌘5 옵션에서 고른 저장 위치
}

apply_dock_autohide() {
  has_dock_changes=true
  defaults write com.apple.dock autohide -bool false || return 1   # 자동 숨김: 끔
  defaults write com.apple.dock autohide-delay -float 5            # 자동 숨김을 켜면 나타나기까지 5초
}

# 동작 값: 1 = 동작 없음, 10 = 디스플레이 잠자기. 수정키 비트는 단축키와 같다.
apply_hot_corners() {
  has_dock_changes=true
  defaults write com.apple.dock wvous-tl-corner -int 10 || return 1       # 왼쪽 위: 디스플레이 잠자기
  defaults write com.apple.dock wvous-tl-modifier -int 917504 || return 1 #   ⌃⌥⇧ 를 누른 채로 모서리에 갈 때만
  defaults write com.apple.dock wvous-br-corner -int 1 || return 1        # 오른쪽 아래: 동작 없음 (기본값인 빠른 메모를 끔)
  defaults write com.apple.dock wvous-br-modifier -int 0
}

apply_finder_show_extensions() {
  has_finder_changes=true
  defaults write -g AppleShowAllExtensions -bool true
}

apply_finder_show_hidden_files() {
  has_finder_changes=true
  defaults write com.apple.finder AppleShowAllFiles -bool true   # Finder에서 ⇧⌘. 로 잠시 끌 수 있음
}

apply_finder_list_view() {
  has_finder_changes=true
  defaults write com.apple.finder FXPreferredViewStyle -string Nlsv   # 폴더별로 따로 정한 보기는 그대로
}

apply_finder_group_by_date_added() {
  has_finder_changes=true
  defaults write com.apple.finder FXPreferredGroupBy -string "Date Added"
}

# "라벨|함수". 질문은 "<라벨>할까요?" 로 만든다.
steps=(
  "한영 전환 단축키(⇧Space) 적용|apply_input_source_hotkeys"
  "스크린샷 단축키(⌃⌥⇧V·C·X, ⇧⌘3 끔) 적용|apply_screenshot_hotkeys"
  "Spotlight 단축키(⌥Space) 적용|apply_spotlight_hotkeys"
  "Mission Control·Space·데스크탑 단축키(⌘↑↓←→, ⌘D) 적용|apply_mission_control_hotkeys"
  "그 밖에 꺼 둔 단축키(키보드 탐색·VoiceOver·빠른 메모 등) 적용|apply_disabled_hotkeys"
  "키 반복 속도 가장 빠르게 설정|apply_key_repeat"
  "F1, F2 등을 표준 기능 키로 쓰도록 설정|apply_standard_function_keys"
  "🌐 키를 이모티콘 및 기호 보기로 설정|apply_globe_key"
  "자동 대문자·마침표·맞춤법 수정을 끄도록 설정|apply_text_autocorrection_off"
  "스크린샷을 다운로드 폴더에 파일로 저장하도록 설정|apply_screenshot_saving"
  "Dock 자동 숨김 끔(지연 5초 값 포함) 설정|apply_dock_autohide"
  "핫 코너(왼쪽 위 ⌃⌥⇧+디스플레이 잠자기, 오른쪽 아래 끔) 설정|apply_hot_corners"
  "Finder 모든 파일 확장자 보기 설정|apply_finder_show_extensions"
  "Finder 숨김 파일 보기 설정|apply_finder_show_hidden_files"
  "Finder 기본 보기를 목록으로 설정|apply_finder_list_view"
  "Finder 그룹을 추가된 날짜로 설정|apply_finder_group_by_date_added"
)

main() {
  run_steps "${steps[@]}"
  local steps_result=$?

  # 단축키는 로그아웃 없이 바로 반영되게 하고, 스크린샷·Dock·Finder 는 다시 띄워 설정을 읽게 한다.
  if [ "$has_hotkey_changes" = true ]; then
    /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
  fi
  if [ "$has_screenshot_changes" = true ]; then
    killall SystemUIServer
  fi
  if [ "$has_dock_changes" = true ]; then
    killall Dock
  fi
  if [ "$has_finder_changes" = true ]; then
    killall Finder
  fi

  exit "$steps_result"
}

# curl ... | bash 로 실행하면 스크립트가 표준입력으로 들어온다.
# 끝까지 받은 뒤에만 실행되도록 마지막 줄에서 main 을 부르고, 표준입력을 터미널로 바꾼다.
main "$@" < /dev/tty
