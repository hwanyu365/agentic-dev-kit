#!/bin/sh
# 압축은 세션이 스스로 알 수 있는 드문 신호다 → 그 직후에 이관 판단을 떠올리게 한다.
top=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
grep -q '^## 자율 범위' "$top/CLAUDE.md" 2>/dev/null || exit 0
common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
dir=$(dirname "$common")/.adk
# 실행 중에는 이관하지 않는다. 실행 중의 판정은 auto-continue.sh 와 같다.
if [ -f "$dir/auto-owner" ]; then
  if [ -f "$dir/auto" ]; then grep -q '^end=' "$dir/auto" || exit 0
  else grep -q '^running=1$' "$dir/auto-owner" && exit 0
  fi
fi
echo '압축이 일어났다 → 작업 단위 경계에서 /adk:handoff 의 판단으로 이어 갈지 새 세션으로 넘길지 정한다.'
