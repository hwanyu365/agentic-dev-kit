#!/bin/sh
# 함께 쓰는 로컬 자원의 점유 절차가 스킬과 틀에서 이어지는지 검사한다.
. "$(dirname "$0")/git-env.sh"
. "$(dirname "$0")/fail-fast.sh"
R=$(cd "$(dirname "$0")/.." && pwd)
fail=0
has() { grep -qF -- "$3" "$R/$2" || { echo "FAIL $1 $2: '$3' 없음"; failed; }; }
D=plugins/adk/skills/tdd/resources.md

for w in '--git-common-dir)")/.adk/resources' '`자원	세션	PID	용도`' '실제 상태(포트는 listen 여부' '그 줄만 지운다' '실제로 쥔 프로세스' '/proc/$!/winpid'; do has TC#190 $D "$w"; done
has TC#191 $D '자기 줄을 지운다'
has TC#191 plugins/adk/skills/handoff/SKILL.md '.adk/resources` 의 자기 줄'
has TC#192 $D '남의 것이다 → 끄지 않는다'
has TC#193 plugins/adk/skills/tdd/SKILL.md '[resources.md](resources.md)'
for f in CLAUDE.md plugins/adk/template/CLAUDE.md; do has TC#193 $f '기록과 실제 상태를 확인하고, 남의 것은 끄지 않는다'; done

[ "$fail" = 0 ] && echo PASS
exit "$fail"
