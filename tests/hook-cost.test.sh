#!/bin/sh
# 모든 Bash 명령 직전에 도는 게이트가 판정 대상이 아닌 명령에서 부르는 외부 명령을 센다.
. "$(dirname "$0")/git-env.sh"
. "$(dirname "$0")/fail-fast.sh"
A=$(cd "$(dirname "$0")/.." && pwd)
H=$A/plugins/adk/template/.claude/hooks
fail=0
sh=$(command -v sh) && awk=$(command -v awk) || { echo "FAIL 준비: sh·awk 없음"; exit 1; }
r=$(mktemp -d); trap 'rm -rf "$r"' EXIT
mkdir -p "$r/bin" "$r/repo"
printf '#!%s\necho x >> "%s"\nexec "%s" "$@"\n' "$sh" "$r/awk.log" "$awk" > "$r/bin/awk"
chmod +x "$r/bin/awk"
git init -q "$r/repo" || exit 1

# TC#152 판정 대상이 아닌 명령: awk 한 번만 부르고 통과한다
for g in commit-gate merge-gate; do
  for c in 'ls -la' 'git status' 'gh pr view 12' 'echo merge'; do
    : > "$r/awk.log"
    out=$(cd "$r/repo" && printf '{"tool_input":{"command":"%s"}}' "$c" | PATH="$r/bin" "$sh" "$H/$g.sh" 2>&1); rc=$?
    n=$(wc -l < "$r/awk.log" | tr -d ' ')
    [ "$rc" -eq 0 ] && [ "$n" -eq 1 ] || { echo "FAIL TC#152 $g '$c': 종료 코드 $rc, awk $n 회 $out"; failed; }
  done
done
# TC#152 PATH 를 좁혀도 막을 명령은 막는다
for x in 'commit-gate|git commit -n -m x' 'merge-gate|gh pr merge 12 --squash --admin'; do
  g=${x%%|*}; c=${x#*|}
  (cd "$r/repo" && printf '{"tool_input":{"command":"%s"}}' "$c" | PATH="$r/bin" "$sh" "$H/$g.sh" >/dev/null 2>&1); rc=$?
  [ "$rc" -eq 2 ] || { echo "FAIL TC#152 $g '$c': 종료 코드 $rc (기대 2)"; failed; }
done

[ "$fail" -eq 0 ] && echo "hook-cost ok"
exit "$fail"
