#!/bin/sh
# 플러그인 hooks/precompact.sh 검사: 임시 저장소에서 ADK 저장소 여부만 바꿔 출력을 비교한다.
. "$(dirname "$0")/git-env.sh"
. "$(dirname "$0")/fail-fast.sh"
R=$(cd "$(dirname "$0")/.." && pwd)
h=$R/plugins/adk/hooks/precompact.sh
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
fail=0

git init -q "$tmp/adk" && printf '# p\n\n## 자율 범위: `merge`\n' > "$tmp/adk/CLAUDE.md"
git init -q "$tmp/plain" && printf '# p\n' > "$tmp/plain/CLAUDE.md"

out=$(cd "$tmp/adk" && sh "$h" < /dev/null)
case "$out" in *'백로그 분류'*'조회'*) ;; *) echo "FAIL TC#157 ADK 저장소 압축 지시에 백로그 재조회 줄 없음: $out"; failed ;; esac
case "$out" in *'진행 구성'*'느린 확인'*'예상'*'실제'*) ;; *) echo "FAIL TC#169 ADK 저장소 압축 지시에 진행 구성·느린 확인 횟수 줄 없음: $out"; failed ;; esac
out=$(cd "$tmp/plain" && sh "$h" < /dev/null)
[ -z "$out" ] || { echo "FAIL TC#157 ADK 저장소가 아닌데 출력함: $out"; failed; }

[ $fail -eq 0 ] && echo PASS || exit 1
