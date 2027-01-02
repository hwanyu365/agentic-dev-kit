#!/bin/sh
# 작업 습관 규칙이 틀·adk 의 원칙과 절차 문서에 남아 있는지 검사한다.
. "$(dirname "$0")/git-env.sh"
. "$(dirname "$0")/fail-fast.sh"
R=$(cd "$(dirname "$0")/.." && pwd)
fail=0
section() { awk -v h="## $1" 'index($0, h) == 1 { on = 1; next } /^## / { on = 0 } on' "$R/$2"; }
has() { # TC 파일 절 고정문자열
  section "$3" "$2" | grep -qF -- "$4" || { echo "FAIL $1 $2 '$3' 절: '$4' 없음"; failed; }
}

for f in CLAUDE.md plugins/adk/template/CLAUDE.md; do
  for x in '진입점부터 판정까지 읽은 뒤에만 확정' '"가설" 로 표시' '어느 것이 낸 증상인지' '이유는 확인하지 못했다고' '검색 0건이 아니라' '확정한 원인에는 읽은 위치를 함께'; do
    has TC#181 "$f" '원칙' "$x"
  done
  has TC#181 "$f" 'GIT' '`[원인]` 은 확인한 원인만'
done
for x in '읽은 위치와 함께' '"가설" 이다' '원인이 가설인 채로 고치지 않는다' '조사를 이어 가거나, 막힌 이유와 필요한 것을 보고' '재현 테스트가 기대한 이유로 실패하면'; do
  has TC#181 plugins/adk/skills/spec/SKILL.md '1. 읽기' "$x"
done
has TC#181 plugins/adk/skills/verify/SKILL.md '4. 보고' '이유는 확인하지 못했다고'

[ "$fail" = 0 ] && echo PASS
exit "$fail"
