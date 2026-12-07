#!/bin/sh
# 템플릿 .githooks/pre-commit 검사: 실제 저장소·워크트리에서 git commit 을 돌려, 커밋되는 작업 트리 기준으로 막는지 본다.
. "$(dirname "$0")/git-env.sh"
. "$(dirname "$0")/fail-fast.sh"
W=$(cd "$(dirname "$0")/.." && pwd)/plugins/adk/template
fail=0
r=$(mktemp -d); trap 'rm -rf "$r"' EXIT
mkdir -p "$r/m/.claude/hooks" "$r/m/.github" "$r/m/.githooks" "$r/m/docs"
cp "$W/.github/spec-trace.sh" "$r/m/.github/"
grep -v '{{' "$W/.github/secret-files.regex" > "$r/m/.github/secret-files.regex"
cp "$W/.githooks/pre-commit" "$r/m/.githooks/"
cp "$W/.claude/hooks/hooks-path.sh" "$r/m/.claude/hooks/"
awk '{ if ($0 == "{{VERIFY_CMD}}") print "true"; else print }' "$W/.claude/hooks/verify.sh" > "$r/m/.claude/hooks/verify.sh"
printf '# s\n' > "$r/m/docs/specification.md"
cd "$r/m" && git init -q && git config user.email t@t && git config user.name t && git add -A && git commit -qm i && git worktree add -q ../wt -b x || { echo "FAIL 준비"; exit 1; }
t() { [ "$2" = "$3" ] || { echo "FAIL $1: 기대 $3, 실제 $2"; failed; }; }
c() { git "$@" >/dev/null 2>&1; echo $?; }
v() { (cd "$1" && sh .claude/hooks/verify.sh >/dev/null 2>&1); echo $?; }

# 세션 시작 hook 이 hook 경로를 설정한다 → verify.sh 를 돌리지 않은 클론도 커밋 검사를 거친다
t "hook 경로 설정 전" "$(git config --get core.hooksPath)" ""
t "세션 시작 hook" "$(sh .claude/hooks/hooks-path.sh >/dev/null 2>&1; echo $?)" 0
t "세션 시작 hook 이 hook 경로 설정" "$(git config --get core.hooksPath)" ".githooks"
echo z > z.txt; git add z.txt
t "검증 없이 커밋" "$(c commit -m z)" 1
git rm -q --cached z.txt; rm z.txt; git config --unset core.hooksPath

# verify.sh 도 hook 경로를 설정하고, 다른 경로면 실패한다
t "검증 통과" "$(v "$r/m")" 0
t "검증이 hook 경로 설정" "$(git config --get core.hooksPath)" ".githooks"
git config core.hooksPath /elsewhere
t "다른 hook 경로면 검증 실패" "$(v "$r/m")" 2
t "다른 hook 경로면 커밋 직전 확인 실패" "$(sh .claude/hooks/hooks-path.sh --check >/dev/null 2>&1; echo $?)" 2
git config core.hooksPath .githooks
# 실행 권한은 Windows 에서 chmod -x 가 듣지 않아 Linux 에서만 검사된다
if chmod -x .githooks/pre-commit 2>/dev/null && [ ! -x .githooks/pre-commit ]; then
  t "실행 권한이 없으면 커밋 직전 확인 실패" "$(sh .claude/hooks/hooks-path.sh --check >/dev/null 2>&1; echo $?)" 2
  v "$r/m" >/dev/null; [ -x .githooks/pre-commit ] || { echo "FAIL 검증이 pre-commit 실행 권한을 되살리지 않음"; failed; }
fi

# 커밋되는 작업 트리의 기록으로 판정한다 (명령 형태와 무관)
echo a > a.txt
git add a.txt; t "검증 뒤 변경" "$(c commit -m a)" 1
v "$r/m" >/dev/null
t "검증 뒤 커밋" "$(c commit -m a)" 0
echo b > "$r/wt/b.txt"; git -C "$r/wt" add b.txt
t "main 만 검증 → git -C 워크트리 커밋" "$(c -C ../wt commit -m b)" 1
t "main 만 검증 → alias 로 워크트리 커밋" "$(c -C ../wt -c alias.ci=commit ci -m b)" 1
t "워크트리 검증" "$(v "$r/wt")" 0
t "워크트리 검증 → git -C 워크트리 커밋" "$(c -C ../wt commit -m b)" 0
echo c >> a.txt; v "$r/m" >/dev/null
t "검증 뒤 commit -a (임시 index)" "$(c commit -a -m c)" 0
echo d >> a.txt
t "검증 뒤 변경 → commit -a" "$(c commit -a -m d)" 1
git checkout -q -- a.txt
: > "$r/wt/.env"; v "$r/wt" >/dev/null; echo e > "$r/wt/e.txt"; git -C "$r/wt" add e.txt; v "$r/wt" >/dev/null
t "워크트리 미추적 비밀 파일" "$(c -C ../wt commit -m e)" 1
rm "$r/wt/.env"; v "$r/wt" >/dev/null
t "비밀 파일 제거 뒤" "$(c -C ../wt commit -m e)" 0
mv "$r/wt/.github/secret-files.regex" "$r/sf"; echo f > "$r/wt/f.txt"; git -C "$r/wt" add -A; v "$r/wt" >/dev/null
t "비밀 파일 정규식이 없으면 커밋 차단" "$(c -C ../wt commit -m f)" 1
# 빈 목록은 grep 이 오류 없이 아무 파일에도 맞지 않는다 → 정규식 검사와 별개로 막아야 한다
: > "$r/wt/.github/secret-files.regex"; git -C "$r/wt" add -A; v "$r/wt" >/dev/null
t "비밀 파일 정규식이 비면 커밋 차단" "$(c -C ../wt commit -m f)" 1
mv "$r/sf" "$r/wt/.github/secret-files.regex"
# TC#133 grep 이 해석하지 못하는 정규식은 대조 결과가 비어도 통과가 아니다
cp "$r/wt/.github/secret-files.regex" "$r/sf"; printf 'a(\n' >> "$r/wt/.github/secret-files.regex"; echo g > "$r/wt/g.txt"; git -C "$r/wt" add -A
t "TC#133 정규식 오류 저장소의 검증 통과" "$(v "$r/wt")" 0
t "TC#133 해석되지 않는 정규식 줄이 있으면 커밋 차단" "$(c -C ../wt commit -m g)" 1
cp "$r/sf" "$r/wt/.github/secret-files.regex"; git -C "$r/wt" add -A; v "$r/wt" >/dev/null
t "TC#133 그 줄을 지우면 통과" "$(c -C ../wt commit -m g)" 0

# TC#134 CI 의 Guard secrets step 도 정규식 오류·추적된 비밀 파일을 실패로 읽는다
py=$(command -v python3 || command -v python) || { echo "FAIL TC#134 python 없음"; exit 1; }
guard() { # workflow 파일 → 시험 저장소에서 Guard secrets run 의 종료 코드
  run=$(PYTHONIOENCODING=utf-8 "$py" -c 'import sys, yaml
for j in yaml.safe_load(open(sys.argv[1], encoding="utf-8"))["jobs"].values():
    for s in j.get("steps", []):
        if s.get("name") == "Guard secrets": print(s["run"])' "$1") && [ -n "$run" ] || { echo "run 없음"; return; }
  (cd "$r/ci" && bash -e -c "$run" >/dev/null 2>&1); echo $?
}
mkdir -p "$r/ci/.github" && cp "$r/sf" "$r/ci/.github/secret-files.regex" && echo a > "$r/ci/a.txt" && git -C "$r/ci" init -q && git -C "$r/ci" add -A || { echo "FAIL TC#134 준비"; exit 1; }
for wf in "$W/.github/workflows/ci.yml" "$W/../../../.github/workflows/test.yml"; do
  n=${wf##*/}
  cp "$r/sf" "$r/ci/.github/secret-files.regex"; git -C "$r/ci" rm -q --cached --ignore-unmatch .env; rm -f "$r/ci/.env"
  t "TC#134 $n 맞는 파일 없음 → 통과" "$(guard "$wf")" 0
  printf 'a(\n' >> "$r/ci/.github/secret-files.regex"
  t "TC#134 $n 해석되지 않는 정규식 줄 → 실패" "$(guard "$wf")" 1
  cp "$r/sf" "$r/ci/.github/secret-files.regex"; : > "$r/ci/.env"; git -C "$r/ci" add -f .env
  t "TC#134 $n 추적된 비밀 파일 → 실패" "$(guard "$wf")" 1
done

# TC#136 /adk:verify 의 목록 확인 명령도 정규식 오류를 종료 코드로 드러낸다
vc=$(awk -F'`' '/secret-files\.regex <\/dev\/null/ { print $2; exit }' "$W/../skills/verify/SKILL.md")
[ -n "$vc" ] || { echo "FAIL TC#136 verify 에 목록 확인 명령 없음"; failed; }
cp "$r/sf" "$r/ci/.github/secret-files.regex"
t "TC#136 정상 목록 → 1 이하" "$( (cd "$r/ci" && sh -c "$vc" >/dev/null 2>&1); [ $? -le 1 ] && echo ok)" ok
printf 'a(\n' >> "$r/ci/.github/secret-files.regex"
t "TC#136 해석되지 않는 줄 → 2 이상" "$( (cd "$r/ci" && sh -c "$vc" >/dev/null 2>&1); [ $? -ge 2 ] && echo ok)" ok

# 기존 .git/hooks 가 있으면 hook 경로를 바꾸지 않고 실패한다 → 기존 hook 이 조용히 꺼지지 않는다
mkdir -p "$r/n/.claude/hooks" "$r/n/.githooks" && cp "$r/m/.claude/hooks/"* "$r/n/.claude/hooks/" && cp -r "$r/m/.github" "$r/m/docs" "$r/n/" && cp "$W/.githooks/pre-commit" "$r/n/.githooks/"
(cd "$r/n" && git init -q && printf '#!/bin/sh
exit 0
' > .git/hooks/commit-msg)
t "기존 hook 이 있으면 세션 시작 hook 실패" "$(cd "$r/n" && sh .claude/hooks/hooks-path.sh >/dev/null 2>&1; echo $?)" 2
t "기존 hook 이 있으면 hook 경로 그대로" "$(git -C "$r/n" config --get core.hooksPath)" ""
t "기존 hook 이 있으면 검증 실패" "$(v "$r/n")" 2
# hook 경로가 맞지 않으면 커밋 명령 직전 hook 이 막는다 → pre-commit 이 돌지 않는 클론에서도 커밋이 조용히 통과하지 않는다
t "hook 경로가 틀린 클론의 커밋 직전 확인" "$(cd "$r/n" && sh .claude/hooks/hooks-path.sh --check >/dev/null 2>&1; echo $?)" 2
t "hook 경로가 틀린 클론의 확인은 설정을 바꾸지 않음" "$(git -C "$r/n" config --get core.hooksPath)" ""
mkdir -p "$r/o/.claude/hooks" "$r/o/.githooks" && cp "$r/m/.claude/hooks/hooks-path.sh" "$r/o/.claude/hooks/" && cp "$W/.githooks/pre-commit" "$r/o/.githooks/" && git -C "$r/o" init -q
t "hook 경로가 비어 있는 클론의 커밋 직전 확인" "$(cd "$r/o" && sh .claude/hooks/hooks-path.sh --check >/dev/null 2>&1; echo $?)" 2
t "커밋 직전 확인은 빈 hook 경로를 설정하지 않음" "$(git -C "$r/o" config --get core.hooksPath)" ""
# TC#137 전역에만 다른 hook 경로가 있으면 로컬을 덮지 않고, 그 저장소에서 전역 hook 이 꺼진다는 것과 함께 안내한다
mkdir -p "$r/q/.claude/hooks" "$r/q/.githooks" && cp "$r/m/.claude/hooks/hooks-path.sh" "$r/q/.claude/hooks/" && cp "$W/.githooks/pre-commit" "$r/q/.githooks/" && git -C "$r/q" init -q
printf '[core]\n\thooksPath = /elsewhere\n' > "$r/gg"
o=$(cd "$r/q" && GIT_CONFIG_GLOBAL="$r/gg" sh .claude/hooks/hooks-path.sh 2>&1); rc=$?
t "TC#137 전역에만 다른 hook 경로 → 실패" "$rc" 2
t "TC#137 로컬 hook 경로는 그대로 비어 있음" "$(git -C "$r/q" config --local --get core.hooksPath)" ""
case "$o" in *"git config --local core.hooksPath .githooks"*) ;; *) echo "FAIL TC#137 안내에 --local 설정 명령 없음: $o"; failed ;; esac
case "$o" in *"꺼진다"*) ;; *) echo "FAIL TC#137 안내에 전역 hook 이 꺼진다는 문구 없음: $o"; failed ;; esac
t "TC#137 커밋 직전 확인도 실패" "$(cd "$r/q" && GIT_CONFIG_GLOBAL="$r/gg" sh .claude/hooks/hooks-path.sh --check >/dev/null 2>&1; echo $?)" 2
t "hook 경로가 맞는 클론의 커밋 직전 확인" "$(cd "$r/m" && sh .claude/hooks/hooks-path.sh --check >/dev/null 2>&1; echo $?)" 0

# 세션 시작 hook 과 pre-commit 을 건너뛰는 명령의 deny
s="$W/.claude/settings.json"
grep -q 'hooks-path.sh' "$s" || { echo "FAIL settings.json 에 세션 시작 hook(hooks-path.sh) 없음"; failed; }
for p in '"if": "Bash(git commit*)"' '"if": "Bash(git * commit*)"'; do
  grep -qF "$p" "$s" || { echo "FAIL settings.json 에 커밋 직전 hook 경로 확인($p) 없음"; failed; }
done
grep -qF 'hooks-path.sh --check' "$s" || { echo "FAIL settings.json 에 hooks-path.sh --check 없음"; failed; }
for p in 'Bash(git *--no-veri*)' 'Bash(git commit -n*)' 'Bash(git commit * -n *)' 'Bash(git commit * -n)' 'Bash(git * commit -n*)' 'Bash(git * commit * -n *)' 'Bash(git * commit * -n)' 'Bash(*hooksPath*)' 'Bash(*hookspath*)' 'Bash(*HOOKSPATH*)' 'Bash(*GIT_CONFIG*)' 'Bash(git *commit-tree*)' 'Bash(git *hash-object*)'; do
  grep -qF "\"$p\"" "$s" || { echo "FAIL settings.json deny 에 $p 없음"; failed; }
done
[ $fail -eq 0 ] && echo PASS || exit 1
