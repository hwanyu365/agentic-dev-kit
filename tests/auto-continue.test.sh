#!/bin/sh
# 플러그인 hooks/auto-continue.sh(Stop)·auto-prompt.sh(UserPromptSubmit) 검사: 임시 저장소에서 hook 입력(JSON 원문)과 .adk 파일 유무를 바꿔 출력·파일을 비교한다.
. "$(dirname "$0")/git-env.sh"
. "$(dirname "$0")/fail-fast.sh"
R=$(cd "$(dirname "$0")/.." && pwd)
h=$R/plugins/adk/hooks/auto-continue.sh
hp=$R/plugins/adk/hooks/auto-prompt.sh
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
on() { mkdir -p "$1/.adk" && printf 'done=2\nissue=7\n' > "$1/.adk/auto" && printf 'started=x\n' > "$1/.adk/auto-owner"; }
on "$adk"; on "$plain"
# hook 이 부르는 gh 를 바꾼다: GH_OUT 을 그대로 내고 GH_RC 로 끝난다. 기본은 열린 이슈 없음.
mkdir "$tmp/bin" && printf '#!/bin/sh\n[ "${GH_RC:-0}" = 0 ] || exit "$GH_RC"\nprintf "%%b" "${GH_OUT-}"\n' > "$tmp/bin/gh" && chmod +x "$tmp/bin/gh" || exit 1
PATH=$tmp/bin:$PATH; GH_OUT=''; GH_RC=0; export PATH GH_OUT GH_RC

j() { printf '{"session_id":"s","hook_event_name":"Stop","stop_hook_active":%s,"permission_mode":"%s"%s}' "$1" "$2" "$3"; }
run() { (cd "$1" && printf '%s' "$2" | sh "$h"); }
block() { # TC 설명 디렉터리 입력
  out=$(run "$3" "$4"); rc=$?
  [ $rc -eq 0 ] || { echo "FAIL $1 $2: 종료 코드 $rc"; failed; return; }
  case "$out" in *'"decision"'*'"block"'*) ;; *) echo "FAIL $1 $2: block 아님: $out"; failed; return ;; esac
  case "$out" in *'"reason"'*'처리 2건'*'cycle.md'*) ;; *) echo "FAIL $1 $2: 이유에 처리 수·절차 경로 없음: $out"; failed ;; esac
}
silent() { # TC 설명 디렉터리 입력
  out=$(run "$3" "$4"); rc=$?
  [ $rc -eq 0 ] && [ -z "$out" ] || { echo "FAIL $1 $2: 기대 무출력·0, 실제 $rc: $out"; failed; }
}
hint() { # TC 설명 디렉터리 입력
  out=$(run "$3" "$4"); rc=$?
  [ $rc -eq 0 ] || { echo "FAIL $1 $2: 종료 코드 $rc"; failed; return; }
  case "$out" in *'"decision"'*) echo "FAIL $1 $2: block 됨: $out"; failed; return ;; esac
  case "$out" in *'"systemMessage"'*dontAsk*) ;; *) echo "FAIL $1 $2: dontAsk 안내 없음: $out"; failed ;; esac
  case "$out" in *'"systemMessage"'*'dontAsk 또는 auto'*) ;; *) echo "FAIL $1 $2: auto 안내 없음: $out"; failed ;; esac
}
# 백그라운드 작업 목록만 바꾼 dontAsk 입력. 대기 안내가 이유에 있는 block 이어야 한다.
bg() { j false dontAsk ",\"background_tasks\":[$1]"; }
bgblock() { # TC 설명 작업목록
  out=$(run "$adk" "$(bg "$3")"); rc=$?
  [ $rc -eq 0 ] || { echo "FAIL $1 $2: 종료 코드 $rc"; failed; return; }
  case "$out" in *'"decision"'*'"block"'*'gh pr checks'*'--watch'*) ;; *) echo "FAIL $1 $2: 대기 명령 안내가 있는 block 아님: $out"; failed ;; esac
}

block TC#118 "dontAsk·백그라운드 키 없음" "$adk" "$(j false dontAsk '')"
block TC#118 "백그라운드 빈 배열" "$adk" "$(j false dontAsk ',"background_tasks":[]')"
block TC#118 "백그라운드 빈 배열 공백" "$adk" "$(j false dontAsk ',"background_tasks" : [ ]')"
block TC#118 "stop_hook_active true" "$adk" "$(j true dontAsk '')"
block TC#118 "auto 모드" "$adk" "$(j false auto '')"
block TC#118 "auto 모드·백그라운드 빈 배열" "$adk" "$(j false auto ',"background_tasks":[]')"
out=$(run "$adk" "$(j false dontAsk '')")
printf '%s' "$out" | python3 -c 'import json,sys; d=json.loads(sys.stdin.buffer.read().decode("utf-8")); assert d["decision"]=="block" and d["reason"]' 2>/dev/null || { echo "FAIL TC#118 JSON 으로 파싱되지 않음: $out"; failed; }

rm "$adk/.adk/auto-owner"
silent TC#119 ".adk/auto-owner 없음 (.adk/auto 만 있음)" "$adk" "$(j false dontAsk '')"
on "$adk"; rm "$adk/.adk/auto"
silent TC#119 "running 없이 .adk/auto 없음 (시작 절차 중)" "$adk" "$(j false dontAsk '')"
on "$adk"
silent TC#119 "ADK 저장소 아님" "$plain" "$(j false dontAsk '')"
silent TC#119 "허용 대기 작업 실행 중" "$adk" "$(bg '{"id":"b1","type":"shell","status":"running","command":"gh pr checks 12 --watch"}')"
silent TC#119 "허용 대기 작업 여러 줄 JSON" "$adk" "$(printf '{"hook_event_name":"Stop","permission_mode":"dontAsk","background_tasks":[\n  {"id":"b1","type":"subagent","agent_type":"Explore"}\n]}')"
silent TC#119 "입력 없음" "$adk" ""
silent TC#119 "JSON 아님" "$adk" "not json"
hint TC#119 "default 모드" "$adk" "$(j false default '')"
hint TC#119 "acceptEdits 모드" "$adk" "$(j false acceptEdits '')"
hint TC#119 "plan 모드" "$adk" "$(j false plan '')"
hint TC#119 "bypassPermissions 모드" "$adk" "$(j false bypassPermissions '')"
hint TC#119 "auto 로 시작하는 다른 값" "$adk" "$(j false autoEdits '')"
silent TC#119 "auto 모드·허용 대기 작업 실행 중" "$adk" "$(j false auto ',"background_tasks":[{"id":"b1","type":"shell","command":"gh run watch 345"}]')"
hint TC#119 "모드 키 없음" "$adk" '{"session_id":"s","hook_event_name":"Stop","stop_hook_active":false}'

block TC#120 "링크된 워크트리 cwd" "$tmp/wt" "$(j false dontAsk '')"
[ -e "$tmp/wt/.adk/auto" ] && { echo "FAIL TC#120 준비: 워크트리에 .adk/auto 가 있음"; failed; }

silent TC#125 "subagent·workflow" "$adk" "$(bg '{"id":"a","type":"subagent"},{"id":"w","type":"workflow","name":"x"}')"
silent TC#125 "gh pr checks --watch --fail-fast" "$adk" "$(bg '{"id":"a","type":"shell","command":"gh pr checks 12 --watch --fail-fast"}')"
silent TC#125 "gh run watch --exit-status" "$adk" "$(bg '{"id":"a","type":"shell","command":"gh run watch 345 --exit-status"}')"
out=$(run "$adk" "$(bg '{"id":"a","type":"shell","status":"completed","command":"sleep 99999"},{"id":"b","type":"monitor","status":"killed"}')")
case "$out" in *'"block"'*'처리 2건'*) case "$out" in *'gh pr checks'*) echo "FAIL TC#125 종료 상태 항목만: 대기 안내가 붙음: $out"; failed ;; esac ;; *) echo "FAIL TC#125 종료 상태 항목만: 작업 없음과 같은 block 아님: $out"; failed ;; esac
bgblock TC#125 "끝나지 않는 tasklist 루프" '{"id":"a","type":"shell","status":"running","command":"until ! tasklist | grep -q \"^$\"; do sleep 1; done; gh pr checks 12"}'
bgblock TC#125 "--watch 없는 gh pr checks" '{"id":"a","type":"shell","command":"gh pr checks 12"}'
bgblock TC#125 "허용 명령 뒤 덧붙임" '{"id":"a","type":"shell","command":"gh pr checks 12 --watch; sleep 9999"}'
bgblock TC#125 "monitor" '{"id":"a","type":"monitor","command":"gh run watch 1"}'
bgblock TC#125 "모르는 종류" '{"id":"a","type":"teammate"}'
bgblock TC#125 "종류 없음" '{"id":"a","command":"gh run watch 1"}'
bgblock TC#125 "명령 없는 shell" '{"id":"a","type":"shell"}'
bgblock TC#125 "허용 작업과 섞인 허용 밖 작업" '{"id":"a","type":"subagent"},{"id":"b","type":"shell","command":"sleep 99999"}'
bgblock TC#125 "모르는 상태" '{"id":"a","type":"shell","status":"paused","command":"sleep 99999"}'
bgblock TC#125 "설명 안의 허용 명령 글자" '{"id":"a","type":"shell","description":"\"command\":\"gh run watch 1\"","command":"sleep 99999"}'
bgblock TC#125 "명령이 붙은 subagent" '{"id":"a","type":"subagent","command":"sleep 99999"}'
bgblock TC#125 "작업 항목 안의 중첩 객체" '{"id":"a","type":"subagent","x":{"type":"shell"}}'
bgblock TC#125 "객체가 아닌 원소" '"a"'
bgblock TC#125 "닫히지 않은 문자열" '{"id":"a","type":"shell","command":"gh run watch 1}'
why() { # 설명 작업목록 이유에-있어야-할-글자
  out=$(run "$adk" "$(bg "$2")")
  W="$3" python3 -c 'import json,os,sys; r=json.loads(sys.stdin.buffer.read().decode("utf-8"))["reason"]; assert os.environ["W"] in r, r' 2>/dev/null <<EOF || { echo "FAIL TC#139 $1: 이유에 $3 없음 또는 JSON 아님: $out"; failed; }
$out
EOF
}
why "모르는 종류" '{"id":"a","type":"teammate","status":"running"}' 'type=teammate status=running'
why "종료 아닌 상태" '{"id":"a","type":"shell","status":"paused","command":"sleep 9"}' 'type=shell status=paused command=sleep 9'
why "허용 밖 shell 명령" '{"id":"a","type":"shell","status":"running","command":"sleep 99999"}' 'command=sleep 99999'
why "따옴표·역슬래시가 든 명령" '{"id":"a","type":"shell","command":"grep \"a\\\\b\" x"}' 'type=shell'
why "한글이 든 긴 명령" '{"id":"a","type":"shell","command":"gh issue comment 1 --body 한글로 쓴 본문이 길게 이어진다 한글로 쓴 본문이 길게 이어진다 한글로 쓴 본문이 길게 이어진다"}' '이어진다'
why "허용 작업 뒤의 허용 밖 작업" '{"id":"a","type":"shell","command":"gh run watch 1"},{"id":"b","type":"monitor"}' 'type=monitor'
why "명령이 붙은 subagent" '{"id":"a","type":"subagent","status":"running","command":"sleep 7"}' 'type=subagent status=running command=sleep 7'
why "중첩 값" '{"id":"a","type":"subagent","x":{"type":"shell"}}' '형식'
why "닫히지 않은 문자열" '{"id":"a","type":"shell","command":"gh run watch 1}' '형식'
out=$(run "$adk" "$(j false dontAsk ',"last_assistant_message":"{\"type\":\"teammate\",\"command\":\"sleep 1\"}","background_tasks":[{"id":"a","type":"subagent"}]')")
[ -z "$out" ] || { echo "FAIL TC#125 다른 필드 문자열 안의 type·command 글자로 판정함: $out"; failed; }

printf 'started=x\nrunning=1\n' > "$adk/.adk/auto-owner"; rm "$adk/.adk/auto"
for m in dontAsk auto; do
  out=$(run "$adk" "$(j false $m '')")
  case "$out" in *'"decision"'*'"block"'*'end='*) ;; *) echo "FAIL TC#126 $m: running=1 인데 .adk/auto 없음 → end= 안내 block 아님: $out"; failed ;; esac
done
hint TC#126 "running=1·.adk/auto 없음·default 모드" "$adk" "$(j false default '')"
on "$adk"
run "$adk" "$(j false dontAsk '')" >/dev/null; run "$adk" "$(j false auto '')" >/dev/null
[ "$(grep -c '^running=1$' "$adk/.adk/auto-owner")" = 1 ] || { echo "FAIL TC#126 block 뒤 running=1 이 한 줄이 아님: $(cat "$adk/.adk/auto-owner")"; failed; }
printf 'done=2\nissue=7\nend=no-items\n' > "$adk/.adk/auto"
silent TC#126 "end= 기록" "$adk" "$(j false dontAsk '')"
[ -e "$adk/.adk/auto-owner" ] && { echo "FAIL TC#126 end= 뒤 .adk/auto-owner 가 남음"; failed; }
on "$adk"

endno() { printf 'done=2\nissue=7\nend=%s\n' "$1" > "$adk/.adk/auto"; printf 'started=x\nrunning=1\n' > "$adk/.adk/auto-owner"; }
GH_OUT='3\tneeds-owner\n4\tauto-run,x\n5\tbug,deferred\n'
endno no-items
silent TC#158 "제외 라벨 이슈만 남음" "$adk" "$(j false dontAsk '')"
[ -e "$adk/.adk/auto-owner" ] && { echo "FAIL TC#158 제외 라벨 이슈만 남았는데 .adk/auto-owner 가 남음"; failed; }
GH_OUT='3\tneeds-owner\n8\t\n9\tbug\n'
for m in dontAsk auto; do
  endno no-items
  out=$(run "$adk" "$(j false $m '')")
  case "$out" in *'"decision"'*'"block"'*'#8 #9'*) ;; *) echo "FAIL TC#158 $m: 처리할 이슈가 남았는데 block·번호 없음: $out"; failed ;; esac
  W=x python3 -c 'import json,sys; json.loads(sys.stdin.buffer.read().decode("utf-8"))' 2>/dev/null <<EOF || { echo "FAIL TC#158 $m: JSON 아님: $out"; failed; }
$out
EOF
  grep -q '^end=' "$adk/.adk/auto" && { echo "FAIL TC#158 $m: end=no-items 가 남음"; failed; }
  grep -q '^done=2$' "$adk/.adk/auto" || { echo "FAIL TC#158 $m: 다른 상태 줄이 사라짐"; failed; }
  [ -f "$adk/.adk/auto-owner" ] || { echo "FAIL TC#158 $m: block 했는데 .adk/auto-owner 를 지움"; failed; }
done
endno owner
silent TC#158 "소유자 종료" "$adk" "$(j false dontAsk '')"
[ -e "$adk/.adk/auto-owner" ] && { echo "FAIL TC#158 end=owner 인데 .adk/auto-owner 가 남음"; failed; }
endno no-items
out=$(run "$adk" "$(j false default '')")
case "$out" in *'"decision"'*) echo "FAIL TC#158 default 모드인데 block: $out"; failed ;; esac
[ -e "$adk/.adk/auto-owner" ] && { echo "FAIL TC#158 default 모드 end= 뒤 .adk/auto-owner 가 남음"; failed; }
GH_RC=1; endno no-items
out=$(run "$adk" "$(j false dontAsk '')")
case "$out" in *'"systemMessage"'*) ;; *) echo "FAIL TC#158 조회 실패 안내 없음: $out"; failed ;; esac
case "$out" in *'"decision"'*) echo "FAIL TC#158 조회 실패인데 block: $out"; failed ;; esac
[ -e "$adk/.adk/auto-owner" ] && { echo "FAIL TC#158 조회 실패 뒤 .adk/auto-owner 가 남음"; failed; }
GH_OUT=''; GH_RC=0
on "$adk"

# UserPromptSubmit
p() { printf '{"session_id":"s","hook_event_name":"UserPromptSubmit","permission_mode":"%s","prompt":"%s"}' "$1" "$2"; }
prun() { (cd "$1" && printf '%s' "$2" | sh "$hp"); }
owner=$adk/.adk/auto-owner
pq() { # TC 설명 디렉터리 입력 → 무출력·0
  out=$(prun "$3" "$4"); rc=$?
  [ $rc -eq 0 ] && [ -z "$out" ] || { echo "FAIL $1 $2: 기대 무출력·0, 실제 $rc: $out"; failed; }
}
rm -f "$owner"
pq TC#127 "시작" "$adk" "$(p default '/adk:auto 시작')"
[ -f "$owner" ] || { echo "FAIL TC#127 /adk:auto 시작 뒤 .adk/auto-owner 없음"; failed; }
printf 'started=old\nrunning=1\n' > "$owner"
pq TC#127 "앞뒤 공백 시작" "$adk" "$(p auto '  /adk:auto  시작 ')"
grep -q '^running=1' "$owner" 2>/dev/null && { echo "FAIL TC#127 다시 시작해도 running=1 이 남음"; failed; }
grep -q '^started=old' "$owner" 2>/dev/null && { echo "FAIL TC#127 다시 시작해도 시작 시각이 그대로"; failed; }
pq TC#127 "종료" "$adk" "$(p auto '/adk:auto 종료')"
[ -e "$owner" ] && { echo "FAIL TC#127 /adk:auto 종료 뒤 .adk/auto-owner 가 남음"; failed; }
for pr in '/adk:auto 시작 x' '/adk:auto 시작. 기획부터' '/adk:auto 시작,x' '/adk:auto 시작\n기획부터'; do
  rm -f "$owner"
  pq TC#127 "덧붙인 시작: $pr" "$adk" "$(p dontAsk "$pr")"
  [ -f "$owner" ] || { echo "FAIL TC#127 '$pr' 뒤 .adk/auto-owner 없음"; failed; }
done
for pr in '/adk:auto 종료. 그만' '/adk:auto 종료 x'; do
  printf 'started=x\n' > "$owner"
  pq TC#127 "덧붙인 종료: $pr" "$adk" "$(p dontAsk "$pr")"
  [ -e "$owner" ] && { echo "FAIL TC#127 '$pr' 뒤 .adk/auto-owner 가 남음"; failed; }
done
printf 'started=x\n' > "$owner"
pq TC#127 "종료 뒤에 글자가 바로 붙음" "$adk" "$(p dontAsk '/adk:auto 종료하지 말고')"
[ -f "$owner" ] || { echo "FAIL TC#127 '/adk:auto 종료하지 말고' 로 .adk/auto-owner 가 지워짐"; failed; }
rm -f "$owner"
for pr in '/adk:auto 시작해' '/adk:auto 시작하지마' 'please /adk:auto 시작' '/adk:auto' '/adk:auto 상태' '/adk:autox 시작'; do
  pq TC#127 "만들지 않음: $pr" "$adk" "$(p dontAsk "$pr")"
  [ -e "$owner" ] && { echo "FAIL TC#127 '$pr' 로 .adk/auto-owner 가 생김"; failed; rm -f "$owner"; }
done
pq TC#127 "다른 키의 같은 글자" "$adk" '{"hook_event_name":"UserPromptSubmit","note":"/adk:auto 시작","prompt":"hi"}'
[ -e "$owner" ] && { echo "FAIL TC#127 다른 키의 글자로 .adk/auto-owner 가 생김"; failed; rm -f "$owner"; }
pq TC#127 "중첩 객체의 prompt 키" "$adk" '{"hook_event_name":"UserPromptSubmit","x":{"prompt":"/adk:auto 시작"},"prompt":"hi"}'
[ -e "$owner" ] && { echo "FAIL TC#127 중첩 객체의 prompt 로 .adk/auto-owner 가 생김"; failed; rm -f "$owner"; }
pq TC#127 "프롬프트 안의 이스케이프된 키" "$adk" "$(p dontAsk 'x \"prompt\":\"/adk:auto 시작\"')"
[ -e "$owner" ] && { echo "FAIL TC#127 프롬프트 안의 글자로 .adk/auto-owner 가 생김"; failed; rm -f "$owner"; }
pq TC#127 "ADK 저장소 아님" "$plain" "$(p dontAsk '/adk:auto 종료')"
[ -e "$plain/.adk/auto-owner" ] || { echo "FAIL TC#127 ADK 저장소가 아닌데 .adk/auto-owner 를 지움"; failed; }
pq TC#127 "입력 없음" "$adk" ""
pq TC#127 "JSON 아님" "$adk" "not json"
pq TC#127 "Stop 입력" "$adk" "$(j false dontAsk '')"
on "$adk"; rm "$owner"
pq TC#120 "UserPromptSubmit 워크트리 cwd 시작" "$tmp/wt" "$(p dontAsk '/adk:auto 시작')"
[ -f "$owner" ] || { echo "FAIL TC#120 워크트리에서 시작했는데 main 클론 .adk/auto-owner 가 없음"; failed; }
[ -e "$tmp/wt/.adk/auto-owner" ] && { echo "FAIL TC#120 워크트리에 .adk/auto-owner 가 생김"; failed; }
printf 'done=3\nend=no-items\n' > "$adk/.adk/auto"
pq TC#127 "끝난 기록이 있을 때 시작" "$adk" "$(p dontAsk '/adk:auto 시작')"
[ -e "$adk/.adk/auto" ] && { echo "FAIL TC#127 시작 입력 뒤에도 end= 가 있는 .adk/auto 가 남음"; failed; }
[ -f "$owner" ] || { echo "FAIL TC#127 끝난 기록이 있을 때 시작했는데 .adk/auto-owner 없음"; failed; }
silent TC#127 "끝난 기록을 지운 뒤 시작 절차 중 Stop" "$adk" "$(j false dontAsk '')"
[ -f "$owner" ] || { echo "FAIL TC#127 시작 절차 중 Stop 이 .adk/auto-owner 를 지움"; failed; }
on "$adk"
pq TC#127 "실행 중 기록이 있을 때 시작" "$adk" "$(p dontAsk '/adk:auto 시작')"
grep -q '^done=2$' "$adk/.adk/auto" 2>/dev/null || { echo "FAIL TC#127 end= 없는 .adk/auto 를 시작 입력이 지움"; failed; }

on "$adk"
for m in default acceptEdits plan bypassPermissions; do
  out=$(prun "$adk" "$(p $m '계속')"); rc=$?
  [ $rc -eq 0 ] || { echo "FAIL TC#128 $m: 종료 코드 $rc"; failed; continue; }
  printf '%s' "$out" | python3 -c 'import json,sys; d=json.loads(sys.stdin.buffer.read().decode("utf-8"))["hookSpecificOutput"]; assert d["hookEventName"]=="UserPromptSubmit" and "dontAsk 또는 auto" in d["additionalContext"]' 2>/dev/null || { echo "FAIL TC#128 $m: 모드 안내 문맥 없음: $out"; failed; }
done
out=$(prun "$adk" '{"hook_event_name":"UserPromptSubmit","prompt":"계속"}')
case "$out" in *additionalContext*) ;; *) echo "FAIL TC#128 모드 키 없음: 안내 없음: $out"; failed ;; esac
pq TC#128 "dontAsk" "$adk" "$(p dontAsk '계속')"
pq TC#128 "auto" "$adk" "$(p auto '계속')"
pq TC#128 "/adk:auto 상태" "$adk" "$(p default '/adk:auto 상태')"
rm "$owner"; pq TC#128 ".adk/auto-owner 없음" "$adk" "$(p default '계속')"
on "$adk"; printf 'done=2\nend=owner\n' > "$adk/.adk/auto"; pq TC#128 "end= 기록" "$adk" "$(p default '계속')"

for s in "$R/.claude/settings.json" "$R/plugins/adk/template/.claude/settings.json"; do
  python3 -c 'import json,sys; assert "Edit(//**/.adk/auto-owner)" in json.load(open(sys.argv[1], encoding="utf-8"))["permissions"]["deny"]' "$s" 2>/dev/null || { echo "FAIL TC#129 $s deny 에 Edit(//**/.adk/auto-owner) 없음"; failed; }
done

[ $fail -eq 0 ] && echo PASS || exit 1
