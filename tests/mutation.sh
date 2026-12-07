#!/bin/sh
# 보안 경계 mutation: 목록의 조건마다 그 줄을 바꾼 사본에서 지정한 테스트가 실패하는지 본다.
# 사용: mutation.sh <저장소 루트> <목록>
# 목록 한 행 = 파일<TAB>바꿀 줄에 든 문자열<TAB>대신 넣을 줄<TAB>실패해야 할 테스트. # 으로 시작하는 줄과 빈 줄은 건너뛴다.
# 바꿀 줄은 정확히 한 줄에만 맞아야 한다 → 코드가 바뀌어 mutation 이 공허해지면 실패로 드러난다.
# 행은 작업자 MUTATION_JOBS(기본 CPU 수)개가 나눠 돌린다. 작업자마다 사본이 따로 있다 → 한 행의 mutation 이 동시에 도는 다른 행의 테스트에 섞이지 않는다.
# MUTATION_SHARD=i/n 이면 (행 번호 - 1) % n == i 인 행만 돈다 → 러너 여럿이 목록을 나눈다. 행 번호는 목록 전체 기준이다.
# mutation 한 사본의 테스트에는 ADK_FAIL_FAST=1 을 준다 → 잡힌 행은 첫 실패에서 끝난다. 원본 확인은 끝까지 돈다.
root=$1; list=$2
[ -d "$root" ] && [ -f "$list" ] || { echo "사용: $0 <저장소 루트> <목록>" >&2; exit 2; }
N=1; I=0
if [ -n "${MUTATION_SHARD+x}" ]; then
  case $MUTATION_SHARD in
    [0-9]*/[0-9]*) I=${MUTATION_SHARD%/*}; N=${MUTATION_SHARD#*/} ;;
    *) N=x ;;
  esac
  case $I$N in *[!0-9]*) N=0 ;; esac
  [ "$N" -gt 0 ] && [ "$I" -lt "$N" ] || { echo "MUTATION_SHARD 형식 오류: '$MUTATION_SHARD' (i/n, 0 <= i < n)" >&2; exit 2; }
  # 분할은 이 실행의 행에만 건다 → 테스트가 다시 부르는 mutation.sh 에 넘기면 그 안의 행이 걸러진다.
  unset MUTATION_SHARD
fi
w=$(mktemp -d); trap 'rm -rf "$w"' EXIT
mkdir "$w/base" "$w/out"
(cd "$root" && git ls-files -co --exclude-standard | tar cf - -T -) | (cd "$w/base" && tar xf -) || { echo "사본을 만들지 못함" >&2; exit 2; }
# 테스트가 git 저장소를 전제할 수 있다
(cd "$w/base" && git init -q && git add -A && git -c user.email=m@m -c user.name=m commit -qm base) || exit 2

rows=$(grep -v '^#' "$list" | grep -v '^[[:space:]]*$')
[ -n "$rows" ] || { echo "목록이 비어 있음" >&2; exit 1; }

J=${MUTATION_JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null)}
case $J in ''|*[!0-9]*|0) J=1 ;; esac
echo "작업자 $J" >&2

# 원본에서 실패하는 테스트는 mutation 을 판정할 수 없다 → 이 shard 가 맡은 행의 테스트를 작업자 수만큼 나눠 확인한다
printf '%s\n' "$rows" | awk -F'\t' -v n="$N" -v i="$I" '(NR - 1) % n == i && NF == 4 { print $4 }' | sort -u > "$w/tests"
k=0
while [ "$k" -lt "$J" ]; do
  (
    m=0
    while IFS= read -r t; do
      m=$((m + 1))
      [ $(( (m - 1) % J )) -eq "$k" ] || continue
      (cd "$w/base" && sh "$t" >/dev/null 2>&1) || echo "$t" >> "$w/base-fail"
    done < "$w/tests"
  ) &
  k=$((k + 1))
done
wait
if [ -s "$w/base-fail" ]; then
  while IFS= read -r t; do echo "FAIL 원본에서 $t 가 실패함 → mutation 판정 불가" >&2; done < "$w/base-fail"
  exit 1
fi

# 결과 한 줄 = 행 번호<TAB>1(stdout)·2(stderr)<TAB>문구 → 작업자가 끝난 뒤 행 번호 순서로 낸다.
work() { # 작업자 번호(0부터)
  c=$w/c$1; o=$w/out/$1
  cp -R "$w/base" "$c" || { printf '0\t2\t작업자 %s 사본을 만들지 못함\n' "$1" > "$o"; return; }
  : > "$o"
  n=0; m=0
  printf '%s\n' "$rows" | while IFS= read -r row; do
    n=$((n + 1))
    [ $(( (n - 1) % N )) -eq "$I" ] || continue
    m=$((m + 1))
    [ $(( (m - 1) % J )) -eq "$1" ] || continue
    nf=$(printf '%s\n' "$row" | awk -F'\t' '{ print NF }')
    [ "$nf" -eq 4 ] || { printf '%s\t2\tFAIL 행 %s: 칸이 4개가 아님 (%s)\n' "$n" "$n" "$nf" >> "$o"; continue; }
    f=$(printf '%s\n' "$row" | cut -f1); t=$(printf '%s\n' "$row" | cut -f4)
    [ -f "$c/$f" ] || { printf '%s\t2\tFAIL 행 %s: %s 없음 → 적용되지 않음\n' "$n" "$n" "$f" >> "$o"; continue; }
    cp "$c/$f" "$c/.adk-orig"
    printf '%s\n' "$row" > "$c/.adk-row"
    awk -v rowf="$c/.adk-row" '
      BEGIN { getline r < rowf; split(r, a, "\t"); find = a[2]; rep = a[3] }
      index($0, find) { hit++; print rep; next }
      { print }
      END { if (hit != 1) { print hit + 0 > "/dev/stderr"; exit 3 } }
    ' "$c/.adk-orig" > "$c/$f" 2>"$c/.adk-hit"
    rc=$?
    if [ "$rc" -ne 0 ]; then
      printf '%s\t2\tFAIL 행 %s: %s 에서 '\''%s'\'' 가 %s줄에 맞음 → 적용되지 않음 (정확히 한 줄이어야 함)\n' "$n" "$n" "$f" "$(printf '%s\n' "$row" | cut -f2)" "$(cat "$c/.adk-hit")" >> "$o"
    elif (cd "$c" && ADK_FAIL_FAST=1 sh "$t" >/dev/null 2>&1); then
      printf '%s\t2\tFAIL 행 %s: %s '\''%s'\'' 를 바꿔도 %s 가 통과 → 살아남음\n' "$n" "$n" "$f" "$(printf '%s\n' "$row" | cut -f2)" "$t" >> "$o"
    else
      printf '%s\t1\tkilled %s: %s — %s\n' "$n" "$n" "$f" "$t" >> "$o"
    fi
    cat "$c/.adk-orig" > "$c/$f"
    (cd "$c" && git checkout -q -- . && git clean -qfdx -e .adk-orig -e .adk-row -e .adk-hit)
  done
}

k=0
while [ "$k" -lt "$J" ]; do work "$k" & k=$((k + 1)); done
wait

fail=0
k=0
while [ "$k" -lt "$J" ]; do [ -f "$w/out/$k" ] || { echo "FAIL 작업자 $k 결과 없음" >&2; fail=1; }; k=$((k + 1)); done
sort -t "$(printf '\t')" -k1,1n "$w"/out/* > "$w/all"
while IFS="$(printf '\t')" read -r n s msg; do
  if [ "$s" = 1 ]; then printf '%s\n' "$msg"; else printf '%s\n' "$msg" >&2; fail=1; fi
done < "$w/all"
exit "$fail"
