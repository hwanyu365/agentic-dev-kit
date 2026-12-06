#!/bin/sh
# 플러그인 hooks/auto-continue.sh 검사: 임시 저장소에서 Stop 입력(JSON 원문)과 .adk/auto 유무를 바꿔 출력을 비교한다.
R=$(cd "$(dirname "$0")/.." && pwd)
h=$R/plugins/adk/hooks/auto-continue.sh
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
fail=0

adk=$tmp/adk
git init -q "$adk" || exit 1
printf '# p\n\n## 자율 범위: `merge`\n' > "$adk/CLAUDE.md"
git -C "$adk" add CLAUDE.md && git -C "$adk" -c user.name=t -c user.email=t@t commit -qm init || exit 1
git -C "$adk" worktree add -q "$tmp/wt" -b wt 2>/dev/null || exit 1
plain=$tmp/plain
git init -q "$plain" && printf '# p\n' > "$plain/CLAUDE.md"
for d in "$adk" "$plain"; do mkdir -p "$d/.adk" && printf 'done=2\nissue=7\n' > "$d/.adk/auto"; done

j() { printf '{"session_id":"s","hook_event_name":"Stop","stop_hook_active":%s,"permission_mode":"%s"%s}' "$1" "$2" "$3"; }
run() { (cd "$1" && printf '%s' "$2" | sh "$h"); }
block() { # TC 설명 디렉터리 입력
  out=$(run "$3" "$4"); rc=$?
  [ $rc -eq 0 ] || { echo "FAIL $1 $2: 종료 코드 $rc"; fail=1; return; }
  case "$out" in *'"decision"'*'"block"'*) ;; *) echo "FAIL $1 $2: block 아님: $out"; fail=1; return ;; esac
  case "$out" in *'"reason"'*'처리 2건'*'cycle.md'*) ;; *) echo "FAIL $1 $2: 이유에 처리 수·절차 경로 없음: $out"; fail=1 ;; esac
}
silent() { # TC 설명 디렉터리 입력
  out=$(run "$3" "$4"); rc=$?
  [ $rc -eq 0 ] && [ -z "$out" ] || { echo "FAIL $1 $2: 기대 무출력·0, 실제 $rc: $out"; fail=1; }
}
hint() { # TC 설명 디렉터리 입력
  out=$(run "$3" "$4"); rc=$?
  [ $rc -eq 0 ] || { echo "FAIL $1 $2: 종료 코드 $rc"; fail=1; return; }
  case "$out" in *'"decision"'*) echo "FAIL $1 $2: block 됨: $out"; fail=1; return ;; esac
  case "$out" in *'"systemMessage"'*dontAsk*) ;; *) echo "FAIL $1 $2: dontAsk 안내 없음: $out"; fail=1 ;; esac
  case "$out" in *'"systemMessage"'*'dontAsk 또는 auto'*) ;; *) echo "FAIL $1 $2: auto 안내 없음: $out"; fail=1 ;; esac
}

block TC#118 "dontAsk·백그라운드 키 없음" "$adk" "$(j false dontAsk '')"
block TC#118 "백그라운드 빈 배열" "$adk" "$(j false dontAsk ',"background_tasks":[]')"
block TC#118 "백그라운드 빈 배열 공백" "$adk" "$(j false dontAsk ',"background_tasks" : [ ]')"
block TC#118 "stop_hook_active true" "$adk" "$(j true dontAsk '')"
block TC#118 "auto 모드" "$adk" "$(j false auto '')"
block TC#118 "auto 모드·백그라운드 빈 배열" "$adk" "$(j false auto ',"background_tasks":[]')"
out=$(run "$adk" "$(j false dontAsk '')")
printf '%s' "$out" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["decision"]=="block" and d["reason"]' 2>/dev/null || { echo "FAIL TC#118 JSON 으로 파싱되지 않음: $out"; fail=1; }

rm "$adk/.adk/auto"
silent TC#119 ".adk/auto 없음" "$adk" "$(j false dontAsk '')"
printf 'done=2\nissue=7\n' > "$adk/.adk/auto"
silent TC#119 "ADK 저장소 아님" "$plain" "$(j false dontAsk '')"
silent TC#119 "백그라운드 작업 실행 중" "$adk" "$(j false dontAsk ',"background_tasks":[{"id":"b1","type":"shell"}]')"
silent TC#119 "백그라운드 작업 여러 줄 JSON" "$adk" "$(printf '{"hook_event_name":"Stop","permission_mode":"dontAsk","background_tasks":[\n  {"id":"b1"}\n]}')"
silent TC#119 "입력 없음" "$adk" ""
silent TC#119 "JSON 아님" "$adk" "not json"
hint TC#119 "default 모드" "$adk" "$(j false default '')"
hint TC#119 "acceptEdits 모드" "$adk" "$(j false acceptEdits '')"
hint TC#119 "plan 모드" "$adk" "$(j false plan '')"
hint TC#119 "bypassPermissions 모드" "$adk" "$(j false bypassPermissions '')"
hint TC#119 "auto 로 시작하는 다른 값" "$adk" "$(j false autoEdits '')"
silent TC#119 "auto 모드·백그라운드 작업 실행 중" "$adk" "$(j false auto ',"background_tasks":[{"id":"b1","type":"shell"}]')"
hint TC#119 "모드 키 없음" "$adk" '{"session_id":"s","hook_event_name":"Stop","stop_hook_active":false}'

block TC#120 "링크된 워크트리 cwd" "$tmp/wt" "$(j false dontAsk '')"
[ -e "$tmp/wt/.adk/auto" ] && { echo "FAIL TC#120 준비: 워크트리에 .adk/auto 가 있음"; fail=1; }

[ $fail -eq 0 ] && echo PASS || exit 1
