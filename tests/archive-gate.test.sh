#!/bin/sh
# 플러그인 hooks/archive-gate.sh 검사: 인계한 세션의 자기 보관을 확인 전에는 막고, 무관한 세션은 막지 않는다.
. "$(dirname "$0")/git-env.sh"
. "$(dirname "$0")/fail-fast.sh"
R=$(cd "$(dirname "$0")/.." && pwd)
h=$R/plugins/adk/hooks/archive-gate.sh
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
fail=0
g() { git -C "$tmp/repo" -c user.email=t@t -c user.name=t "$@"; }

git init -q "$tmp/repo"
printf '# p\n\n## 자율 범위: `merge`\n' > "$tmp/repo/CLAUDE.md"
printf '.adk/\n.env\nnode_modules/\n' > "$tmp/repo/.gitignore"
g add -A && g commit -qm base
g worktree add -q "$tmp/wt" -b w
mkdir -p "$tmp/repo/.adk"
plain=$tmp/plain.jsonl; handed=$tmp/handed.jsonl
echo '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"cat .adk/handoff.md"}}]}}' > "$plain"
echo '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t1","name":"mcp__ccd_session__start_session","input":{"prompt":".adk/handoff.md 를 읽고 이어 가라"}}]}}' > "$handed"

# run <cwd> <전사> <대상 id> → 종료 코드
run() {
  printf '{"session_id":"sid-1","transcript_path":"%s","cwd":"%s","hook_event_name":"PreToolUse","tool_name":"mcp__ccd_session_mgmt__archive_session","tool_input":{"session_id":"%s"}}' "$2" "$1" "$3" |
    sh "$h" > "$tmp/out" 2>&1
}
expect() { # TC 기대 코드 설명 cwd 전사 대상
  run "$4" "$5" "$6"; rc=$?
  [ "$rc" = "$2" ] || { echo "FAIL $1 $3: rc=$rc $(cat "$tmp/out")"; failed; }
}

expect TC#194 0 '인계하지 않은 세션' "$tmp/wt" "$plain" self
expect TC#194 0 '다른 세션을 보관' "$tmp/wt" "$handed" local_abc
expect TC#195 2 '대조 기록 없음' "$tmp/wt" "$handed" self
grep -q 'sid-1' "$tmp/out" || { echo "FAIL TC#195 이유에 기록할 값 없음"; failed; }
expect TC#195 2 '전사를 읽지 못함' "$tmp/wt" "$tmp/none.jsonl" self
echo sid-0 > "$tmp/repo/.adk/transfer-ok"
expect TC#195 2 '다른 세션의 대조 기록' "$tmp/wt" "$handed" self
echo sid-1 > "$tmp/repo/.adk/transfer-ok"
expect TC#195 0 '대조 기록 있음' "$tmp/wt" "$handed" self
expect TC#195 2 '쓴 기록은 한 번만' "$tmp/wt" "$handed" self
printf 'sid-1\r\n' > "$tmp/repo/.adk/transfer-ok"
expect TC#195 0 'CRLF 기록' "$tmp/wt" "$handed" self
echo sid-1 > "$tmp/repo/.adk/transfer-ok"
echo x > "$tmp/wt/new.txt"
expect TC#196 2 '커밋하지 않은 변경' "$tmp/wt" "$handed" self
rm "$tmp/wt/new.txt"
mkdir -p "$tmp/wt/node_modules/a" && : > "$tmp/wt/node_modules/a/i.js"
expect TC#196 0 '의존성 산출물만 있음' "$tmp/wt" "$handed" self
echo sid-1 > "$tmp/repo/.adk/transfer-ok"
: > "$tmp/wt/.env"
expect TC#196 2 '워크트리의 무시 파일' "$tmp/wt" "$handed" self
grep -q '\.env' "$tmp/out" || { echo "FAIL TC#196 이유에 파일 이름 없음"; failed; }
: > "$tmp/repo/.env"
expect TC#196 0 'main 클론의 무시 파일은 지워지지 않음' "$tmp/repo" "$handed" self

tr -d ' \r\n' < "$R/plugins/adk/hooks/hooks.json" | grep -qF '"matcher":"mcp__ccd_session_mgmt__archive_session","hooks":[{"type":"command","command":"sh\"${CLAUDE_PLUGIN_ROOT}/hooks/archive-gate.sh\"","onFailure":"block"}]' ||
  { echo "FAIL TC#197 hooks.json 등록 없음"; failed; }

S=$R/plugins/adk/skills
has() { grep -qF -- "$3" "$S/$2" || { echo "FAIL $1 $2: '$3' 없음"; failed; }; }
for w in '브랜치·파일이 인계와 맞는지' '다시 확인받고' '숫자만 올린다' '소유자 메시지만' '"빠진 것 없음"' '원문 그대로' '(handoff #N)' '감시·백그라운드 명령' '.adk/transfer-ok'; do has TC#198 handoff/SKILL.md "$w"; done
has TC#199 ship/cleanup.md '--ignored'
has TC#199 ship/cleanup.md '지우기 전에 목록을 보여 주고 묻는다'

[ "$fail" = 0 ] && echo PASS
exit "$fail"
