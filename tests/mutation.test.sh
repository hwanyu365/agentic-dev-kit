#!/bin/sh
# mutation 실행기 자체 검사: 잡힌 mutation 만 통과시키고, 적용되지 않거나 살아남은 mutation 은 실패시키는지 본다.
. "$(dirname "$0")/git-env.sh"
. "$(dirname "$0")/fail-fast.sh"
A=$(cd "$(dirname "$0")/.." && pwd)
fail=0
r=$(mktemp -d); trap 'rm -rf "$r"' EXIT
t() { [ "$2" = "$3" ] || { echo "FAIL $1: 기대 $3, 실제 $2"; failed; }; }
T=$(printf '\t')

mkdir -p "$r/p/src" "$r/p/tests"
cat > "$r/p/src/gate.sh" <<'EOF'
[ "$1" = ok ] || exit 2
echo pass
EOF
cat > "$r/p/tests/gate.test.sh" <<'EOF'
d=$(cd "$(dirname "$0")/.." && pwd)
sh "$d/src/gate.sh" no >/dev/null 2>&1 && exit 1
exit 0
EOF
printf 'echo weak\n' > "$r/p/tests/weak.test.sh"
cd "$r/p" && git init -q && git add -A && git -c user.email=t@t -c user.name=t commit -qm i || { echo "FAIL 준비"; exit 1; }
cd "$A" || exit 1

m() { printf '%s\n' "$1" > "$r/list"; sh "$A/tests/mutation.sh" "$r/p" "$r/list" >"$r/out" 2>&1; echo $?; }

t "TC#2 테스트가 잡는 mutation 은 통과" "$(m "src/gate.sh${T}[ \"\$1\" = ok ] || exit 2${T}:${T}tests/gate.test.sh")" 0
t "TC#2 테스트가 잡지 못하는 mutation 은 실패" "$(m "src/gate.sh${T}[ \"\$1\" = ok ] || exit 2${T}:${T}tests/weak.test.sh")" 1
grep -q '살아남음' "$r/out" || { echo "FAIL TC#2 살아남은 mutation 을 보고하지 않음"; failed; }
t "TC#2 대상 줄이 없으면 실패" "$(m "src/gate.sh${T}[ \"\$1\" = gone ] || exit 2${T}:${T}tests/gate.test.sh")" 1
grep -q '적용되지 않음' "$r/out" || { echo "FAIL TC#2 적용되지 않은 mutation 을 보고하지 않음"; failed; }
printf '[ "$1" = ok ] || exit 2\n' >> "$r/p/src/gate.sh"
t "TC#2 대상 줄이 둘 이상이면 실패" "$(m "src/gate.sh${T}[ \"\$1\" = ok ] || exit 2${T}:${T}tests/gate.test.sh")" 1
git -C "$r/p" checkout -q -- src/gate.sh
t "TC#2 원본 테스트가 실패하면 mutation 판정 전에 실패" "$(printf 'exit 1\n' > "$r/p/tests/gate.test.sh"; m "src/gate.sh${T}[ \"\$1\" = ok ] || exit 2${T}:${T}tests/gate.test.sh")" 1
git -C "$r/p" checkout -q -- tests/gate.test.sh
t "TC#2 행 형식이 틀리면 실패" "$(m "src/gate.sh${T}only-two")" 1
t "TC#2 원본 저장소는 바뀌지 않음" "$(git -C "$r/p" status --porcelain | wc -l | tr -d ' ')" 0
# TC#140 행을 작업자 여럿이 나눠 돌려도 판정·행 번호·순서가 같다
k1="src/gate.sh${T}[ \"\$1\" = ok ] || exit 2${T}:${T}tests/gate.test.sh"
s2="src/gate.sh${T}echo pass${T}:${T}tests/gate.test.sh"
mj() { printf '%s\n' "$2" > "$r/list"; MUTATION_JOBS=$1 sh "$A/tests/mutation.sh" "$r/p" "$r/list" >"$r/out" 2>&1; echo $?; }
t "TC#140 작업자 2: 잡힌 행만이면 통과" "$(mj 2 "$k1
$k1
$k1")" 0
grep -q '^작업자 2' "$r/out" || { echo "FAIL TC#140 작업자 2 로 돌지 않음: $(cat "$r/out")"; failed; }
t "TC#140 작업자 2: 살아남은 행이 있으면 실패" "$(mj 2 "$k1
$s2
$k1")" 1
t "TC#140 결과 줄이 행 번호 순서" "$(grep -E '^(killed|FAIL)' "$r/out" | sed -E 's/^killed ([0-9]+).*/\1/; s/^FAIL 행 ([0-9]+).*/\1/' | tr '\n' ' ')" "1 2 3 "
grep -q '^FAIL 행 2: .*살아남음' "$r/out" || { echo "FAIL TC#140 살아남은 행을 그 번호로 보고하지 않음: $(cat "$r/out")"; failed; }
t "TC#140 숫자가 아닌 작업자 수" "$(mj x "$k1")" 0
grep -q '^작업자 1' "$r/out" || { echo "FAIL TC#140 숫자가 아닌 작업자 수가 1 로 돌지 않음: $(cat "$r/out")"; failed; }
t "TC#140 원본 저장소는 바뀌지 않음" "$(git -C "$r/p" status --porcelain | wc -l | tr -d ' ')" 0
# 저장소 목록 전체(tests/mutations.tsv)는 행마다 테스트를 다시 돌려 오래 걸린다 → test.yml 의 mutation job 이 돈다

# TC#146 MUTATION_SHARD 로 나눈 행의 합집합이 전체이고 겹치지 않는다
ms() { printf '%s\n' "$2" > "$r/list"; MUTATION_SHARD=$1 MUTATION_JOBS=1 sh "$A/tests/mutation.sh" "$r/p" "$r/list" >"$r/out" 2>&1; echo $?; }
five="$k1
$k1
$k1
$k1
$k1"
t "TC#146 shard 0/2 통과" "$(ms 0/2 "$five")" 0
a=$(grep '^killed' "$r/out" | sed -E 's/^killed ([0-9]+).*/\1/' | tr '\n' ' ')
t "TC#146 shard 1/2 통과" "$(ms 1/2 "$five")" 0
b=$(grep '^killed' "$r/out" | sed -E 's/^killed ([0-9]+).*/\1/' | tr '\n' ' ')
t "TC#146 shard 0/2 의 행" "$a" "1 3 5 "
t "TC#146 shard 1/2 의 행" "$b" "2 4 "
for v in 2/2 x 1 0/0 -1/2; do
  t "TC#146 shard 형식 오류 $v" "$(ms "$v" "$k1")" 2
done
# TC#146 테스트에 ADK_FAIL_FAST=1 이 전달된다
printf '[ "$ADK_FAIL_FAST" = 1 ] || exit 0\nd=$(cd "$(dirname "$0")/.." && pwd)\nsh "$d/src/gate.sh" no >/dev/null 2>&1 && exit 1\nexit 0\n' > "$r/p/tests/ff.test.sh"
git -C "$r/p" add -A && git -C "$r/p" -c user.email=t@t -c user.name=t commit -qm ff
t "TC#146 ADK_FAIL_FAST 전달" "$(m "src/gate.sh${T}[ \"\$1\" = ok ] || exit 2${T}:${T}tests/ff.test.sh")" 0
# TC#146 MUTATION_SHARD 는 테스트에 전달되지 않는다 → 테스트 안에서 다시 부르는 mutation.sh 의 행이 걸러지지 않는다
printf '[ -z "${MUTATION_SHARD+x}" ] || exit 1\nd=$(cd "$(dirname "$0")/.." && pwd)\nsh "$d/src/gate.sh" no >/dev/null 2>&1 && exit 1\nexit 0\n' > "$r/p/tests/ns.test.sh"
git -C "$r/p" add -A && git -C "$r/p" -c user.email=t@t -c user.name=t commit -qm ns
t "TC#146 MUTATION_SHARD 미전달" "$(ms 0/1 "src/gate.sh${T}[ \"\$1\" = ok ] || exit 2${T}:${T}tests/ns.test.sh")" 0

# TC#147 목록이 가리키는 테스트 파일은 실패 기록을 모두 fail-fast 함수로 한다
for f in $(grep -v '^#' "$A/tests/mutations.tsv" | awk -F'\t' 'NF == 4 { print $4 }' | sort -u); do
  grep -q '^\. "$(dirname "$0")/fail-fast.sh"' "$A/$f" || { echo "FAIL TC#147 $f 가 fail-fast.sh 를 읽지 않음"; failed; }
  n=$(grep -cE 'fail''=1([^0-9]|$)' "$A/$f")
  [ "$n" -eq 0 ] || { echo "FAIL TC#147 $f 에 fail-fast 를 거치지 않는 실패 기록이 $n 곳"; failed; }
done
# TC#147 fail-fast 함수: ADK_FAIL_FAST 가 있으면 첫 실패에서 1 로 끝나고, 없으면 계속한다
ff=$(cd "$r" && ADK_FAIL_FAST=1 sh -c '. "$1"; fail=0; failed; echo after' x "$A/tests/fail-fast.sh"; echo "rc=$?")
t "TC#147 ADK_FAIL_FAST=1 이면 첫 실패에서 끝남" "$ff" "rc=1"
ff=$(cd "$r" && sh -c 'unset ADK_FAIL_FAST; . "$1"; fail=0; failed; echo "after $fail"' x "$A/tests/fail-fast.sh"; echo "rc=$?")
t "TC#147 ADK_FAIL_FAST 없으면 계속" "$ff" "after 1
rc=0"

# TC#145 바뀐 파일이 mutation 과 무관한 경로뿐이면 건너뛴다 (종료 코드 1)
q=$r/q; git init -q "$q" && printf 'x\n' > "$q/a.sh" && git -C "$q" add -A && git -C "$q" commit -qm base || exit 1
git -C "$q" branch base
mn() { (cd "$q" && sh "$A/tests/mutation-needed.sh" "$1" >/dev/null 2>&1); echo $?; }
ch() { # 바꿀 파일들 → base 위의 새 커밋
  git -C "$q" checkout -q -B work base
  for f; do mkdir -p "$q/$(dirname "$f")"; printf 'y\n' >> "$q/$f"; done
  git -C "$q" add -A && git -C "$q" commit -qm w
}
ch docs/spec_x.md README.md CLAUDE.md plugins/adk/.claude-plugin/plugin.json
t "TC#145 문서·version 만 → 건너뜀" "$(mn base)" 1
ch docs/spec_x.md a.sh
t "TC#145 다른 파일 하나라도 → 돈다" "$(mn base)" 0
ch plugins/adk/skills/ship/review.md
t "TC#145 스킬 문서 → 돈다" "$(mn base)" 0
ch sub/README.md
t "TC#145 루트가 아닌 README → 돈다" "$(mn base)" 0
git -C "$q" checkout -q -B work base
t "TC#145 바뀐 파일 없음 → 돈다" "$(mn base)" 0
t "TC#145 base 없음 → 돈다" "$(mn no-such-ref)" 0
t "TC#145 base 인자 없음 → 돈다" "$(mn '')" 0

[ "$fail" -eq 0 ] && echo "mutation ok"
exit "$fail"
