#!/bin/sh
# 작업별 규칙 문서(.claude/guides/<이름>.md)를 그 작업의 명령을 처음 쓸 때 컨텍스트에 넣는다.
# 문서를 못 넣어도 명령은 막지 않는다 → 종료 코드는 언제나 0 이다.
# 사용: guide.sh <이름> | guide.sh reset
name=${1-}
in=$(cat)
field() { printf '%s' "$in" | LC_ALL=C sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" | head -n 1; }
emit() { # stdin 을 additionalContext 로 낸다
  LC_ALL=C awk 'BEGIN { printf "{\"hookSpecificOutput\":{\"hookEventName\":\"PreToolUse\",\"additionalContext\":\"" }
    { gsub(/\r/, ""); gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); gsub(/\t/, "\\t"); printf "%s\\n", $0 }
    END { print "\"}}" }'
}
sid=$(field session_id)
case $sid in *[!A-Za-z0-9_-]*) sid= ;; esac
dir=${TMPDIR:-/tmp}/adk-guide/$sid
if [ "$name" = reset ]; then
  [ -z "$sid" ] || rm -rf "$dir"
  exit 0
fi
# 명령을 하위 명령으로 나누지 못하면 Claude Code 는 if 조건 없이 hook 을 부른다 → 그 작업의 글자가 있는지 직접 본다.
case ${sid:+$name} in
  commit) case $in in *commit*) ;; *) exit 0 ;; esac ;;
  pr) case $in in *"gh pr create"*|*"gh stack merge"*) ;; *) exit 0 ;; esac ;;
  merge) case $in in *"gh pr merge"*|*"gh stack merge"*) ;; *) exit 0 ;; esac ;;
esac
doc=.claude/guides/$name.md
file=${CLAUDE_PROJECT_DIR:-.}/$doc
[ -n "$sid" ] || { echo "hook 입력에서 세션 ID 를 읽지 못해 $doc 를 넣지 못함 → 직접 읽는다" | emit; exit 0; }
[ -r "$file" ] || { echo "$doc 가 없거나 읽을 수 없어 넣지 못함" | emit; exit 0; }
agent=$(field agent_id)
agent=$(printf '%s' "$agent" | tr -cd 'A-Za-z0-9_-')
mark=$dir/${agent:-main}-$name
# 한 명령이 여러 if 에 맞으면 hook 이 동시에 돈다 → 표시를 mkdir 로 먼저 잡는다. 잡지 못한 이유가 이미 있음이 아니면 그냥 넣는다.
mkdir -p "$dir" 2>/dev/null
mkdir "$mark" 2>/dev/null || { [ -d "$mark" ] && exit 0; }
emit < "$file"
exit 0
