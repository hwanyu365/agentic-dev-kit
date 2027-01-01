#!/bin/sh
# 플러그인 hooks/after-compact.sh 검사: 압축 뒤 이관 판단을 떠올리게 하는 줄의 출력 조건.
. "$(dirname "$0")/git-env.sh"
. "$(dirname "$0")/fail-fast.sh"
R=$(cd "$(dirname "$0")/.." && pwd)
h=$R/plugins/adk/hooks/after-compact.sh
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
fail=0

git init -q "$tmp/adk" && printf '# p\n\n## 자율 범위: `merge`\n' > "$tmp/adk/CLAUDE.md"
git init -q "$tmp/plain" && printf '# p\n' > "$tmp/plain/CLAUDE.md"
run() { (cd "$tmp/$1" && sh "$h" < /dev/null); }

out=$(run adk)
case "$out" in *'/adk:handoff'*'새 세션'*) ;; *) echo "FAIL TC#172 ADK 저장소에 판단 줄 없음: $out"; failed ;; esac
out=$(run plain)
[ -z "$out" ] || { echo "FAIL TC#172 ADK 저장소가 아닌데 출력함: $out"; failed; }

mkdir -p "$tmp/adk/.adk" && : > "$tmp/adk/.adk/auto-owner" && printf 'done=0\n' > "$tmp/adk/.adk/auto"
out=$(run adk)
[ -z "$out" ] || { echo "FAIL TC#172 자동 실행 중인데 출력함: $out"; failed; }
printf 'end=owner\n' >> "$tmp/adk/.adk/auto"
out=$(run adk)
[ -n "$out" ] || { echo "FAIL TC#172 끝난 실행 뒤에 출력 없음"; failed; }

# 상태 파일만 사라진 실행은 running=1 이 있으면 아직 실행 중이다.
rm "$tmp/adk/.adk/auto"
printf 'running=1\n' > "$tmp/adk/.adk/auto-owner"
out=$(run adk)
[ -z "$out" ] || { echo "FAIL TC#172 상태 파일 없는 실행 중인데 출력함: $out"; failed; }
: > "$tmp/adk/.adk/auto-owner"
out=$(run adk)
[ -n "$out" ] || { echo "FAIL TC#172 시작 증명만 있는데 출력 없음"; failed; }

# hooks.json 의 SessionStart 에 compact matcher 로 걸려 있어야 돈다.
tr -d ' \r\n' < "$R/plugins/adk/hooks/hooks.json" | grep -qF '"matcher":"compact","hooks":[{"type":"command","command":"sh\"${CLAUDE_PLUGIN_ROOT}/hooks/after-compact.sh\""' ||
  { echo "FAIL TC#172 hooks.json 에 compact 등록 없음"; failed; }

[ $fail -eq 0 ] && echo PASS || exit 1
