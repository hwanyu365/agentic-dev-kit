#!/bin/sh
# 완전 자동화 실행의 시작 증명과 입력 시점 권한 모드 알림.
# 사용자가 입력한 원문은 이 hook 만 받는다 → 소유자가 직접 친 /adk:auto 시작 만 main 클론 .adk/auto-owner 를 만든다.
in=$(tr -d '\r\n')
[ -n "$in" ] || exit 0
# 최상위 객체의 문자열 값만 꺼낸다 → 다른 값 안의 같은 글자는 키로 읽지 않는다.
top_val() {
  printf '%s' "$in" | awk -v want="$1" '
  {
    s = $0; L = length(s); i = 1; d = 0; key = ""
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
        if (j > L) exit
        i = j + 1
        k = i; while (k <= L && substr(s, k, 1) ~ /[ \t]/) k++
        if (substr(s, k, 1) == ":") { key = v; i = k + 1; continue }
        if (d == 1 && key == want) { print v; exit }
        key = ""; continue
      }
      if (c == "{" || c == "[") d++
      else if (c == "}" || c == "]") d--
      if (c != " " && c != "\t") key = ""
      i++
    }
  }'
}
[ "$(top_val hook_event_name)" = UserPromptSubmit ] || exit 0
top=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
grep -q '^## 자율 범위' "$top/CLAUDE.md" 2>/dev/null || exit 0
common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
dir=$(dirname "$common")/.adk
owner=$dir/auto-owner
state=$dir/auto
prompt=$(top_val prompt)

# 덧붙인 글은 줄바꿈이어도 JSON 이스케이프(\n)로 와서 문장부호(\)로 나뉜다.
if printf '%s\n' "$prompt" | grep -qE '^ */adk:auto +시작([[:space:][:punct:]].*)?$'; then
  mkdir -p "$dir" && printf 'started=%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" > "$owner"
  # 끝난 실행의 기록을 남겨 두면 시작 절차 중의 Stop 이 그 end= 를 보고 새 증명을 지운다.
  [ -f "$state" ] && grep -q '^end=' "$state" && rm -f "$state"
  exit 0
fi
if printf '%s\n' "$prompt" | grep -qE '^ */adk:auto +종료([[:space:][:punct:]].*)?$'; then
  rm -f "$owner"
  exit 0
fi
printf '%s\n' "$prompt" | grep -qE '^ */adk:auto( |$)' && exit 0

[ -f "$owner" ] && [ -f "$state" ] || exit 0
grep -q '^end=' "$state" && exit 0
case $(top_val permission_mode) in dontAsk|auto) exit 0 ;; esac
printf '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":"완전 자동화 실행 중(.adk/auto)이지만 지금 권한 모드에서는 Stop hook 이 턴을 이어 가지 않는다. 이 입력에 대한 작업을 시작하기 전에 소유자에게 권한 모드를 dontAsk 또는 auto 로 바꾼 뒤 계속을 입력하거나 /adk:auto 종료 를 지시하라고 먼저 알린다."}}\n'
