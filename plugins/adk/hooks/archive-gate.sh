#!/bin/sh
# 새 세션으로 작업을 넘긴 세션의 자기 보관을, 인계 대조와 남은 파일을 확인하기 전에는 막는다.
# 인계 여부는 전사의 start_session 호출로 안다 → 무관한 세션은 아무 기록 없이 통과한다.
in=$(tr -d '\r\n')
printf '%s' "$in" | grep -q '"session_id" *: *"self"' || exit 0
field() { printf '%s' "$in" | sed -n 's/.*"'"$1"'" *: *"\([^"]*\)".*/\1/p' | sed 's/\\\\/\//g'; }
cd "$(field cwd)" 2>/dev/null || exit 0
top=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
grep -q '^## 자율 범위' "$top/CLAUDE.md" 2>/dev/null || exit 0
log=$(field transcript_path)
if [ -r "$log" ]; then
  grep '"name":"mcp__ccd_session__start_session"' "$log" | grep -q 'handoff\.md' || exit 0
fi
block() { echo "보관을 막음: $1" >&2; exit 2; }

sid=$(printf '%s' "$in" | grep -o '"session_id" *: *"[^"]*"' | sed 's/.*: *"//; s/"$//' | grep -vx self | head -n 1)
common=$(git rev-parse --path-format=absolute --git-common-dir) || block 'git 저장소 위치를 읽지 못함'
ok=$(dirname "$common")/.adk/transfer-ok
[ -n "$sid" ] && tr -d '\r' 2>/dev/null < "$ok" | grep -qxF -- "$sid" ||
  block "인계 대조가 끝난 기록이 없음. 새 세션의 \"빠진 것 없음\" 을 받고 백그라운드 작업·감시를 넘기거나 끝낸 뒤, $ok 에 '$sid' 한 줄을 쓴다 (/adk:handoff 이관)."
dirty=$(git -C "$top" status --porcelain) || block '작업 트리 상태를 읽지 못함'
[ -z "$dirty" ] || block "커밋하지 않은 변경이 있음: $dirty"
# 기록은 한 번의 이관에만 쓴다 → 이어 일하다 다시 넘기면 새 대조가 필요하다.
pass() { { tr -d '\r' < "$ok" | grep -vxF -- "$sid"; } > "$ok.tmp"; mv "$ok.tmp" "$ok"; exit 0; }
# main 클론은 보관해도 지워지지 않는다.
[ "$(git rev-parse --path-format=absolute --git-dir)" = "$common" ] && pass
ignored=$(git -C "$top" ls-files --others --ignored --exclude-standard --directory) || block '무시 파일을 읽지 못함'
left=$(printf '%s\n' "$ignored" | grep -vE '(^|/)(node_modules|build|dist|target|out|\.gradle|__pycache__|\.venv|venv|\.next|\.dart_tool|\.kotlin|\.pytest_cache)(/|$)')
[ -z "$left" ] || block "지워질 워크트리에 무시 파일이 있음. 소유자에게 보이고 옮기거나 지운다: $left"
pass
