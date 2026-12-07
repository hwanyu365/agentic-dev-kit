#!/bin/sh
# 사용: run-all.sh [테스트 파일...] → 인자가 없으면 tests/*.test.sh. 현재 디렉터리 기준 경로다.
# 테스트 파일은 서로 독립이다 → 작업자 TEST_JOBS(기본 CPU 수)개가 나눠 돌리고, 출력은 파일 순서대로 파일마다 묶어 낸다.
[ $# -gt 0 ] || set -- tests/*.test.sh
for f; do [ -f "$f" ] || { echo "테스트 파일 없음: $f" >&2; exit 1; }; done
J=${TEST_JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null)}
case $J in ''|*[!0-9]*|0) J=1 ;; esac
w=$(mktemp -d); trap 'rm -rf "$w"' EXIT

k=0
while [ "$k" -lt "$J" ]; do
  (
    i=0
    for f; do
      i=$((i + 1))
      [ $(( (i - 1) % J )) -eq "$k" ] || continue
      sh "$f" > "$w/$i.out" 2>&1
      echo $? > "$w/$i.rc"
    done
  ) &
  k=$((k + 1))
done
wait

failed=
i=0
for f; do
  i=$((i + 1))
  echo "== $f"
  cat "$w/$i.out" 2>/dev/null
  [ "$(cat "$w/$i.rc" 2>/dev/null)" = 0 ] || failed="$failed $f"
done
[ -z "$failed" ] || { echo "실패:$failed"; exit 1; }
