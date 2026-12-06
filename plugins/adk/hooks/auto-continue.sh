#!/bin/sh
# 완전 자동화 실행(main 클론 .adk/auto) 중이면 턴 종료를 막아 다음 단계로 이어 가게 한다.
# dontAsk·auto 세션에서만 막는다 → 다른 모드는 일상 호출에서 승인 대기로 멈추거나(default·acceptEdits·plan) deny 밖 모든 호출을 허용한다(bypassPermissions).
# 백그라운드 작업이 있으면 막지 않는다 → 그 완료 알림이 다음 턴을 연다.
in=$(tr -d '\r\n')
[ -n "$in" ] || exit 0
printf '%s' "$in" | grep -q '"hook_event_name" *: *"Stop"' || exit 0
top=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
grep -q '^## 자율 범위' "$top/CLAUDE.md" 2>/dev/null || exit 0
common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
state=$(dirname "$common")/.adk/auto
[ -f "$state" ] || exit 0
printf '%s' "$in" | grep -q '"background_tasks" *: *\[ *[^] ]' && exit 0

if ! printf '%s' "$in" | grep -qE '"permission_mode" *: *"(dontAsk|auto)"'; then
  printf '{"systemMessage":"완전 자동화 실행 중(.adk/auto)이지만 권한 모드가 dontAsk·auto 가 아니라 이어 가지 않습니다. 권한 모드를 dontAsk 또는 auto 로 바꾼 뒤 계속을 입력하거나 /adk:auto 종료 를 지시하세요."}\n'
  exit 0
fi

val() { sed -n "s/^$1=//p" "$state" | head -n 1 | tr -cd '0-9'; }
cycle=$(cd "$(dirname "$0")/../skills/auto" 2>/dev/null && pwd)/cycle.md
esc() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
printf '{"decision":"block","reason":"완전 자동화 실행 중 (처리 %s건). %s 를 읽고 다음 단계를 이어 간다. 백로그가 비면 검토로 다음 항목을 찾고, 검토 후 진행할 항목이 없으면 그 파일의 종료 절차를 수행한다."}\n' \
  "$(val done)" "$(esc "$cycle")"
