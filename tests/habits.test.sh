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

for f in CLAUDE.md plugins/adk/template/CLAUDE.md; do
  for x in '그 턴에 저장소에 남긴다' '.claude/guides/' 'handoff 다' '제품 동작은 스펙' '새로 더하지 않는다' '적기 전에 묻는다'; do
    has TC#183 "$f" '원칙' "$x"
  done
done
for x in '소유자가 세션에서 준 지속 규칙' '어기면 되돌리기 어렵거나' '막지 말아야 할 때를 모두 시험' '이유를 보고에 한 줄로' '같은 지적이 두 번째' '특정 명령·시점' 'hook 으로 막기, 그때 문서 넣기' '턴 끝 검사' 'chore 이슈로 등록한다' '시간이 더 크면 올리지 않고'; do
  has TC#183 plugins/adk/skills/ship/followup.md '3-3. 반복 지적 승격' "$x"
done

for f in CLAUDE.md plugins/adk/template/CLAUDE.md; do
  for x in '고치라는 말 없는 질문·지적은 확인해 답만 하고 그 대상은 안 고친다(고칠 것은 제안)' '"이것만" 은 직전 대상에만' '불만·되묻는 말은' '나머지는 확인 대기' '직전 대상에만 적용하고 다른 작업은 멈추지 않는다' 'merge·배포 지시가 아니다' '읽은 쪽을 먼저 밝히고, 되돌리기 어려운 일이면 묻는다'; do
    has TC#201 "$f" '자율 범위' "$x"
  done
done

[ "$fail" = 0 ] && echo PASS
exit "$fail"
