#!/bin/sh
# 완전 자동화 실행 중이면 턴 종료를 막아 다음 단계로 이어 간다.
# 실행 중은 소유자 입력으로만 생기는 main 클론 .adk/auto-owner(auto-prompt.sh) 와 end= 없는 .adk/auto 가 함께 있을 때다 → 세션이 만든 .adk/auto 만으로는 이어 가지 않는다.
# dontAsk·auto 세션에서만 막는다 → 다른 모드는 일상 호출에서 승인 대기로 멈추거나(default·acceptEdits·plan) deny 밖 모든 호출을 허용한다(bypassPermissions).
# 스스로 끝나는 대기 작업만 남았으면 막지 않는다 → 그 완료 알림이 다음 턴을 연다.
in=$(tr -d '\r\n')
[ -n "$in" ] || exit 0
printf '%s' "$in" | grep -q '"hook_event_name" *: *"Stop"' || exit 0
top=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
grep -q '^## 자율 범위' "$top/CLAUDE.md" 2>/dev/null || exit 0
common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
dir=$(dirname "$common")/.adk
owner=$dir/auto-owner
state=$dir/auto
[ -f "$owner" ] || exit 0
if [ -f "$state" ] && grep -q '^end=' "$state"; then rm -f "$owner"; exit 0; fi
if [ ! -f "$state" ]; then grep -q '^running=1$' "$owner" || exit 0; fi

# 실행 중인 백그라운드 작업을 none·ok(모두 허용 목록 안)·bad 로 나눈다.
# 문자열 안의 글자가 판정에 섞이지 않도록 background_tasks 배열 안 객체의 키만 토큰 단위로 읽는다.
bg=$(printf '%s' "$in" | awk '
function judge() {
  if (st ~ /^(completed|failed|killed|stopped|cancelled)$/) return
  n++
  if (ty == "subagent" || ty == "workflow") { if (cmd != "") nope(); return }
  if (ty == "shell" && cmd ~ /^gh (pr checks [0-9]+ --watch( --fail-fast)?|run watch [0-9]+( --exit-status)?)$/) return
  nope()
}
function nope() { bad = 1; if (why == "") why = "type=" ty " status=" st (cmd == "" ? "" : " command=" cmd) }
function form(m) { bad = 1; if (why == "") why = "형식: " m }
{
  s = $0; L = length(s); i = 1; d = 0; inbt = 0; key = ""; tok = ""; n = 0; bad = 0; why = ""
  while (i <= L) {
    c = substr(s, i, 1)
    if (c == "\"") {
      j = i + 1; v = ""
      while (j <= L) {
        e = substr(s, j, 1)
        if (e == "\\") { v = v e substr(s, j + 1, 1); j += 2; continue }
        if (e == "\"") break
        v = v e; j++
      }
      if (j > L) { form("닫히지 않은 문자열"); break }
      tok = v; i = j + 1
      k = i; while (k <= L && substr(s, k, 1) ~ /[ \t]/) k++
      if (substr(s, k, 1) == ":") { key = tok; i = k + 1; continue }
      if (inbt && d == 2) form("객체가 아닌 원소")
      if (inbt && d == 3) { if (key == "type") ty = tok; else if (key == "command") cmd = tok; else if (key == "status") st = tok }
      key = ""; continue
    }
    if (c == "{" || c == "[") {
      if (c == "[" && d == 1 && key == "background_tasks") inbt = 1
      d++
      if (inbt && d == 3 && c == "{") { ty = ""; cmd = ""; st = "" }
      else if (inbt && d >= 3) form("원소 안의 중첩 값")
      key = ""
    } else if (c == "}" || c == "]") {
      if (inbt && d == 3 && c == "}") judge()
      d--
      if (inbt && d == 1) inbt = 0
      key = ""
    } else if (c != " " && c != "\t" && c != ",") {
      if (inbt && d == 2) form("객체가 아닌 원소")
      key = ""
    }
    i++
  }
  print (bad ? "bad" : (n ? "ok" : "none")); if (bad) print why
}')
why=$(printf '%s
' "$bg" | sed -n 2p)
bg=$(printf '%s
' "$bg" | head -n 1)
[ "$bg" = ok ] && exit 0

if ! printf '%s' "$in" | grep -qE '"permission_mode" *: *"(dontAsk|auto)"'; then
  printf '{"systemMessage":"완전 자동화 실행 중(.adk/auto)이지만 권한 모드가 dontAsk·auto 가 아니라 이어 가지 않습니다. 권한 모드를 dontAsk 또는 auto 로 바꾼 뒤 계속을 입력하거나 /adk:auto 종료 를 지시하세요."}\n'
  exit 0
fi

grep -q '^running=1$' "$owner" || printf 'running=1\n' >> "$owner"
cycle=$(cd "$(dirname "$0")/../skills/auto" 2>/dev/null && pwd)/cycle.md
esc() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
if [ ! -f "$state" ]; then
  printf '{"decision":"block","reason":"완전 자동화 실행 중인데 상태 파일 %s 가 없다. 종료하려면 %s 의 종료 절차대로 상태 파일에 end=<사유> 를 남기고, 아니면 기록 이슈·handoff 로 상태 파일을 되살려 이어 간다."}\n' \
    "$(esc "$state")" "$(esc "$cycle")"
  exit 0
fi
val() { sed -n "s/^$1=//p" "$state" | head -n 1 | tr -cd '0-9'; }
wait=''
[ "$bg" = bad ] && wait=' 실행 중인 백그라운드 작업 중 허용 목록 밖 작업이 있다 → 끝나지 않는 작업은 멈추고, 결과를 기다리려면 gh pr checks <번호> --watch 또는 gh run watch <번호> 로 기다린다. 걸린 작업: '"$(esc "$why")"
printf '{"decision":"block","reason":"완전 자동화 실행 중 (처리 %s건). %s 를 읽고 다음 단계를 이어 간다. 백로그가 비면 검토로 다음 항목을 찾고, 검토 후 진행할 항목이 없으면 그 파일의 종료 절차를 수행한다.%s"}\n' \
  "$(val done)" "$(esc "$cycle")" "$wait"
