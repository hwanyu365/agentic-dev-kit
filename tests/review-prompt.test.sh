#!/bin/sh
# 리뷰 job 이 따르는 지시의 gh pr view 는 --json 으로 필드를 정해야 job 권한으로 동작한다.
. "$(dirname "$0")/git-env.sh"
. "$(dirname "$0")/fail-fast.sh"
r=$(cd "$(dirname "$0")/.." && pwd)
fail=0
# TC#75 리뷰 지시의 gh pr view 마다 --json 이 있다
for f in plugins/adk/template/.github/workflows/claude-review.yml .github/workflows/claude-review.yml plugins/adk/skills/ship/review.md; do
  [ -f "$r/$f" ] || { echo "FAIL $f 없음"; failed; continue; }
  grep -q '`gh pr view' "$r/$f" || { echo "FAIL $f 에 이전 라운드 gh pr view 없음"; failed; }
  bad=$(grep -o '`gh pr view [^`]*`' "$r/$f" | grep -v -e '--json')
  [ -z "$bad" ] || { echo "FAIL $f: --json 없는 gh pr view"; printf '%s\n' "$bad"; failed; }
done
# TC#80 리뷰·@claude job 은 권한 모드를 명시한다 → action 기본값(auto mode)이 허용 목록 밖 호출을 검토로 넘기지 않게
mode() { awk '/claude_args: \|/{f=1;next} f&&/^ *[a-z_]+:/{f=0} f' "$1" | grep -o -e '--permission-mode [a-zA-Z]*'; }
for f in plugins/adk/template/.github/workflows/claude-review.yml:default .github/workflows/claude-review.yml:default plugins/adk/template/.github/workflows/claude.yml:acceptEdits .github/workflows/claude.yml:acceptEdits; do
  p=${f%%:*}; want="--permission-mode ${f##*:}"
  [ -f "$r/$p" ] || { echo "FAIL $p 없음"; failed; continue; }
  got=$(mode "$r/$p")
  [ "$got" = "$want" ] || { echo "FAIL $p 의 claude_args 권한 모드: '$got' (기대 '$want')"; failed; }
done
# TC#154 리뷰·스펙 대조 agent 는 테스트·검증 명령을 실행하지 않고 통과 기록을 받는다
for f in plugins/adk/agents/reviewer.md plugins/adk/agents/spec-verifier.md plugins/adk/skills/ship/review.md; do
  [ -f "$r/$f" ] || { echo "FAIL $f 없음"; failed; continue; }
  grep -qF -e 'sh tests/*.test.sh' -e '검증 명령·테스트는 돌린다' "$r/$f" && { echo "FAIL $f 에 테스트·검증 실행 허용 문구"; failed; }
  grep -qF '검증 명령·테스트는 실행하지 않는다' "$r/$f" || { echo "FAIL $f 에 실행하지 않는다는 문구 없음"; failed; }
  grep -qF '통과 기록' "$r/$f" || { echo "FAIL $f 에 통과 기록 문구 없음"; failed; }
done
# TC#155 부르는 쪽은 통과 기록 확인 결과를 넘기고, agent 가 도는 동안 워크트리를 바꾸지 않는다
sec() { awk -v h="$2" 'index($0, "## ") == 1 { f = index($0, h) > 0; next } f' "$r/$1"; }
for x in "plugins/adk/skills/ship/review.md:로컬 리뷰" "plugins/adk/skills/verify/SKILL.md:2. 스펙 전수 대조"; do
  f=${x%%:*}; h=${x#*:}; b=$(sec "$f" "$h")
  [ -n "$b" ] || { echo "FAIL $f 에 '$h' 절 없음"; failed; continue; }
  case $b in *'verify.sh --check'*) ;; *) echo "FAIL $f '$h' 에 verify.sh --check 결과 전달 없음"; failed ;; esac
  case $b in *'워크트리를 바꾸지 않는다'*) ;; *) echo "FAIL $f '$h' 에 워크트리 고정 문구 없음"; failed ;; esac
done
sec plugins/adk/skills/ship/SKILL.md "1-1." | grep -qF '워크트리를 바꾸지 않는다' || { echo "FAIL ship 1-1 에 워크트리 고정 문구 없음"; failed; }
sec plugins/adk/skills/deps/SKILL.md "3. 리뷰" | grep -qF '통과 기록' || { echo "FAIL deps 3 에 통과 기록 전달 없음"; failed; }
[ $fail -eq 0 ] && echo PASS || exit 1
