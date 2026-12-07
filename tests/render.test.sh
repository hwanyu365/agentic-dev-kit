#!/bin/sh
# 템플릿을 고정 값으로 렌더한 저장소가 init 이 약속한 상태(치환 완료·파싱 가능·검증과 커밋 검사 동작)인지 본다.
. "$(dirname "$0")/git-env.sh"
A=$(cd "$(dirname "$0")/.." && pwd)
fail=0
r=$(mktemp -d); trap 'rm -rf "$r"' EXIT
t() { [ "$2" = "$3" ] || { echo "FAIL $1: 기대 $3, 실제 $2"; fail=1; }; }

sh "$A/tests/render.sh" "$r/m" >/dev/null || { echo "FAIL 렌더 실행"; exit 1; }

t "TC#3 렌더 결과에 치환되지 않은 자리표시자가 없음" "$(sh "$A/tests/render.sh" --check-left "$r/m"; echo $?)" 0
mkdir -p "$r/bad" && printf 'a {{VERIFY_CMD}} b\n' > "$r/bad/x.md" && printf 'run: ${{ github.sha }}\n' > "$r/bad/y.yml"
t "TC#3 남은 자리표시자를 찾으면 실패" "$(sh "$A/tests/render.sh" --check-left "$r/bad" >/dev/null 2>&1; echo $?)" 1
rm "$r/bad/x.md"
t "TC#3 GitHub Actions 식은 자리표시자로 보지 않음" "$(sh "$A/tests/render.sh" --check-left "$r/bad" >/dev/null 2>&1; echo $?)" 0

t "TC#3 템플릿 자리표시자 = init 자리표시자 표" "$(sh "$A/tests/render.sh" --check-table "$A/plugins/adk/template" "$A/plugins/adk/skills/init/SKILL.md"; echo $?)" 0
mkdir -p "$r/tpl" && printf '{{PROJECT}} {{NEW_ONE}}\n' > "$r/tpl/a.md" && printf '| `{{PROJECT}}` | x |\n| `{{GONE}}` | y |\n' > "$r/table.md"
o=$(sh "$A/tests/render.sh" --check-table "$r/tpl" "$r/table.md" 2>&1); rc=$?
t "TC#3 표와 템플릿이 어긋나면 실패" "$rc" 1
case "$o" in *NEW_ONE*GONE*|*GONE*NEW_ONE*) ;; *) echo "FAIL TC#3 어긋난 이름을 양쪽 모두 보고하지 않음: $o"; fail=1 ;; esac

t "TC#3 렌더된 YAML·JSON·셸이 파싱됨" "$(sh "$A/tests/render.sh" --check-parse "$r/m"; echo $?)" 0
printf 'a: [\n' > "$r/bad/z.yml"
t "TC#3 파싱되지 않는 YAML 이 있으면 실패" "$(sh "$A/tests/render.sh" --check-parse "$r/bad" >/dev/null 2>&1; echo $?)" 1

# 렌더 저장소의 커밋 검사는 커밋되는 워크트리의 검증 기록으로 판정한다
cd "$r/m" && git init -q && git config user.email t@t && git config user.name t && git add -A && git commit -qm i && git worktree add -q ../wt -b x || { echo "FAIL 렌더 저장소 준비"; exit 1; }
t "TC#4 렌더 저장소 main 에서 verify.sh 통과" "$(sh .claude/hooks/verify.sh >/dev/null 2>&1; echo $?)" 0
t "TC#4 검증 후 hook 경로가 .githooks" "$(git config core.hooksPath)" .githooks
cd "$r/wt" && echo a > a.txt && git add a.txt
t "TC#4 워크트리에서 검증 전 커밋은 막힘" "$(git commit -qm a >/dev/null 2>&1; echo $?)" 1
sh .claude/hooks/verify.sh >/dev/null 2>&1
t "TC#4 워크트리에서 검증 후 커밋은 통과" "$(git commit -qm a >/dev/null 2>&1; echo $?)" 0

# TC#47 브랜치 최신 요구 값이 GIT 절에 렌더되고, update.md 읽는 곳 표가 템플릿 자리표시자를 모두 덮는다
t "TC#107 렌더 저장소에 범위 파일이 있고 유효 줄이 없음" "$(test -f "$r/m/.github/verify-skip-paths" && grep -cvE '^(#|$)' "$r/m/.github/verify-skip-paths")" 0
t "TC#47 렌더 CLAUDE.md 에 브랜치 최신 요구 값" "$(grep -c '브랜치 최신 요구: `끔`' "$r/m/CLAUDE.md")" 1
miss=$(grep -rhoE '\{\{[A-Z_]+\}\}' "$A/plugins/adk/template" | sort -u | while IFS= read -r k; do grep -qF "\`$k\`" "$A/plugins/adk/skills/init/update.md" || echo "$k"; done | tr '\n' ' ')
t "TC#47 update.md 읽는 곳 표에 없는 자리표시자" "$miss" ""
# TC#131 개발 브랜치·머지 방식은 렌더 값을 따르고 템플릿에 고정값이 없다
t "TC#131 CLAUDE.md 개발 브랜치" "$(grep -c '^- 개발 브랜치: `develop`' "$r/m/CLAUDE.md")" 1
t "TC#131 CLAUDE.md 머지 방식" "$(grep -c '^- 머지 방식: `rebase`' "$r/m/CLAUDE.md")" 1
t "TC#131 CLAUDE.md 브랜치 보호" "$(grep -c '^- `develop` 브랜치 보호' "$r/m/CLAUDE.md")" 1
t "TC#131 ci.yml push 대상" "$(grep -c "branches: \['develop'\]" "$r/m/.github/workflows/ci.yml")" 1
t "TC#131 verify.sh 추적성 기준" "$(grep -c 'spec-trace.sh -b origin/develop' "$r/m/.claude/hooks/verify.sh")" 1
t "TC#131 settings.json merge allow" "$(grep -c '"Bash(gh pr merge --rebase:\*)"' "$r/m/.claude/settings.json")" 1
t "TC#131 템플릿의 고정 개발 브랜치·방식" "$(grep -rnE 'origin/main|branches: \[main\]|--squash:\*' "$A/plugins/adk/template")" ""
# TC#132 스킬은 개발 브랜치·머지 방식을 고정해 쓰지 않는다
t "TC#132 스킬의 고정 개발 브랜치·방식" "$(grep -rnE 'origin/main|branches/main|gh (pr|stack) merge[^`]*--squash' "$A/plugins/adk/skills")" ""
[ "$fail" -eq 0 ] && echo "render ok"
exit "$fail"
