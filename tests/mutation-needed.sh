#!/bin/sh
# 사용: mutation-needed.sh <base ref> → 종료 코드 0 이면 mutation 을 돈다, 1 이면 건너뛴다.
# base 이후 바뀐 파일이 모두 mutation 대상 파일·테스트가 읽지 않는 경로면 건너뛴다. 판정하지 못하면 돈다.
base=${1-}
[ -n "$base" ] || exit 0
changed=$(git -c core.quotePath=false diff --name-only --no-renames "$base"...HEAD 2>/dev/null) || exit 0
[ -n "$changed" ] || exit 0
# 템플릿·스킬 문서는 리뷰 기준 테스트가 읽는다 → 루트 문서와 docs/ 만 둔다.
rc=0
printf '%s\n' "$changed" | grep -vqE '^(docs/.+|README\.md|CLAUDE\.md|plugins/adk/\.claude-plugin/plugin\.json)$' || rc=$?
[ "$rc" -eq 1 ] || exit 0
echo "mutation 과 무관한 경로만 바뀜:"
printf '  %s\n' $changed
exit 1
