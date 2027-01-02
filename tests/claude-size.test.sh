#!/bin/sh
# TC#175 늘 읽는 CLAUDE.md 가 커지면 긴 세션에서 중간 규칙을 놓친다 → 넘으면 작업별 규칙을 .claude/guides/ 로 옮긴다.
. "$(dirname "$0")/git-env.sh"
. "$(dirname "$0")/fail-fast.sh"
A=$(cd "$(dirname "$0")/.." && pwd)
max=26000
fail=0
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
sh "$A/tests/render.sh" "$d/r" || { echo "FAIL TC#175 렌더 실패"; exit 1; }
over() { [ "$(wc -c < "$1" | tr -d ' ')" -gt "$max" ]; }
over "$d/r/CLAUDE.md" && { echo "FAIL TC#175 렌더 CLAUDE.md $(wc -c < "$d/r/CLAUDE.md" | tr -d ' ')바이트 > $max"; failed; }
head -c $((max + 1)) /dev/zero > "$d/big"
over "$d/big" || { echo "FAIL TC#175 넘는 파일을 통과시킴"; failed; }
[ "$fail" = 0 ] && echo PASS
exit "$fail"
