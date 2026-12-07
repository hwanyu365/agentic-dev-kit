#!/bin/sh
# tests/run-all.sh: 테스트 파일을 병렬로 돌리고 결과를 파일별로 모은다.
. "$(dirname "$0")/git-env.sh"
A=$(cd "$(dirname "$0")/.." && pwd)
fail=0
r=$(mktemp -d); trap 'rm -rf "$r"' EXIT
t() { [ "$2" = "$3" ] || { echo "FAIL $1: 기대 $3, 실제 $2"; fail=1; }; }

mkdir -p "$r/tests"
printf 'echo a-out\n' > "$r/tests/a.test.sh"
printf 'echo b-out1\nsleep 1\necho b-out2\n' > "$r/tests/b.test.sh"
printf 'echo c-bad\nexit 1\n' > "$r/tests/c.test.sh"
ra() { (cd "$r" && TEST_JOBS=${J:-3} WAIT=${W:-10} sh "$A/tests/run-all.sh" "$@" >"$r/out" 2>&1); echo $?; }

t "TC#148 모두 통과 → 0" "$(ra tests/a.test.sh tests/b.test.sh)" 0
# 파일 머리 뒤에 그 파일의 출력이 이어진다 → 병렬로 돌아도 섞이지 않는다
t "TC#148 출력이 파일별로 묶임" "$(tr '\n' '|' < "$r/out")" "== tests/a.test.sh|a-out|== tests/b.test.sh|b-out1|b-out2|"
t "TC#148 하나 실패 → 1" "$(ra tests/a.test.sh tests/c.test.sh tests/b.test.sh)" 1
tail -n 1 "$r/out" | grep -q 'tests/c.test.sh' || { echo "FAIL TC#148 마지막 줄에 실패한 파일 이름 없음: $(cat "$r/out")"; fail=1; }
grep -q '^c-bad$' "$r/out" || { echo "FAIL TC#148 실패한 파일의 출력이 없음"; fail=1; }
t "TC#148 인자 없음 → tests/*.test.sh 전체" "$(J=2 ra)" 1
grep -q '^== tests/a.test.sh$' "$r/out" && grep -q '^== tests/c.test.sh$' "$r/out" || { echo "FAIL TC#148 기본 목록을 돌지 않음: $(cat "$r/out")"; fail=1; }
t "TC#148 없는 파일 → 실패" "$(ra tests/none.test.sh)" 1
rm -f "$r/tests/"*.test.sh
t "TC#148 테스트 파일이 없음 → 실패" "$(ra)" 1
# 병렬은 실행 시간이 아니라 실행 중 표지로 본다 → 부하가 큰 러너에서도 판정이 같다.
# 파일마다 자기 표지를 남기고 셋이 모두 보일 때까지 기다린다 → 순서대로 돌면 첫 파일이 나머지를 보지 못하고 실패한다.
for x in 1 2 3; do
  printf ': > m%s\nn=0\nwhile [ $n -lt $WAIT ]; do\n  [ -f m1 ] && [ -f m2 ] && [ -f m3 ] && exit 0\n  sleep 1; n=$((n + 1))\ndone\nexit 1\n' "$x" > "$r/tests/s$x.test.sh"
done
t "TC#148 작업자 3 이면 세 파일이 동시에 실행 중" "$(ra)" 0
rm -f "$r"/m?
t "TC#148 작업자 1 이면 동시에 실행되지 않음" "$(J=1 W=2 ra)" 1

[ $fail -eq 0 ] && echo PASS || exit 1
