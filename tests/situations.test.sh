#!/bin/sh
# 항상 확인할 상황 목록이 init 에서 만들어지고 스펙·검증 절차에서 대조되는지 검사한다.
. "$(dirname "$0")/git-env.sh"
. "$(dirname "$0")/fail-fast.sh"
R=$(cd "$(dirname "$0")/.." && pwd)
fail=0
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
section() { awk -v h="## $1" 'index($0, h) == 1 { on = 1; next } /^## / { on = 0 } on' "$2"; }
has() { # TC 파일 절 고정문자열
  section "$3" "$R/$2" | grep -qF -- "$4" || { echo "FAIL $1 $2 '$3' 절: '$4' 없음"; failed; }
}
S=plugins/adk/skills

has TC#184 $S/init/SKILL.md '2. 인터뷰' '| `{{SITUATIONS}}` |'
has TC#184 $S/init/SKILL.md '2. 인터뷰' '해당하는 것만, 없으면 절 없음'
has TC#184 $S/init/SKILL.md '3. 적용' '절을 통째로 `<!-- 항상 확인할 상황: 없음 -->` 한 줄로 바꾼다'
grep -qF '| `{{SITUATIONS}}` |' "$R/$S/init/update.md" || { echo "FAIL TC#184 update.md 읽는 곳 없음"; failed; }
for w in '`<!-- 항상 확인할 상황: 없음 -->` 줄이 있으면 없음' '절도 그 줄도 없으면'; do grep -qF -- "$w" "$R/$S/init/update.md" || { echo "FAIL TC#184 update.md: $w 없음"; failed; }; done
sh "$R/tests/render.sh" "$d/r" || { echo "FAIL TC#184 렌더 실패"; exit 1; }
section '항상 확인할 상황' "$d/r/CLAUDE.md" | grep -qF -- '- 이전 버전에서 업데이트' || { echo "FAIL TC#184 렌더 CLAUDE.md 에 목록 없음"; failed; }

has TC#185 $S/spec/SKILL.md '2. 묻기' '묻기 전에 상황마다 영향을 대조'
has TC#185 $S/spec/SKILL.md '2. 묻기' '`poc` 는 건너뛴다'
has TC#185 $S/spec/SKILL.md '2. 묻기' '스펙 §6 에'
has TC#185 $S/spec/SKILL.md '4. 점검' '빠진 상황이나 이유 없는 "영향 없음"'
has TC#185 $S/spec/SKILL.md '4. 점검' '`poc` 가 아니면'

has TC#186 $S/verify/SKILL.md '3. 변경 범위' '상황별 확인 결과를 PR 본문에'
has TC#186 $S/verify/SKILL.md '3. 변경 범위' '미완료다'
has TC#186 $S/verify/SKILL.md '3. 변경 범위' '확인하지 못한 것은 무엇이 필요한지'
has TC#186 $S/verify/SKILL.md '3. 변경 범위' 'chore 와 성숙도 `poc` 는 건너뛴다'
for f in CLAUDE.md plugins/adk/template/CLAUDE.md; do has TC#185 $f '항상 확인할 상황' 'chore 와 성숙도 `poc` 는 건너뛴다'; done
has TC#184 CLAUDE.md '항상 확인할 상황' '`/adk:init --update`'
for f in .github/pull_request_template.md plugins/adk/template/.github/pull_request_template.md; do
  has TC#186 $f '검증' '항상 확인할 상황'
done

[ "$fail" = 0 ] && echo PASS
exit "$fail"
