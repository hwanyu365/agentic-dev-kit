#!/bin/sh
# 템플릿 .claude/hooks/merge-gate.sh 의 merge 명령 해석 검사 (네트워크 없이 --parse 로).
. "$(dirname "$0")/git-env.sh"
. "$(dirname "$0")/fail-fast.sh"
g=$(cd "$(dirname "$0")/.." && pwd)/plugins/adk/template/.claude/hooks/merge-gate.sh
fail=0
t() { # 기대값 JSON
  got=$(printf '%s' "$2" | sh "$g" --parse 2>&1); rc=$?
  if [ "$1" = deny ]; then [ $rc -eq 2 ] || { echo "FAIL(deny 기대) $2 → $got"; failed; }
  else [ $rc -eq 0 ] && [ "$got" = "$1" ] || { echo "FAIL($1) $2 → $got"; failed; }; fi
}
t '11 abc1234' '{"tool_input":{"command":"gh pr merge 11 --squash --match-head-commit abc1234 --body \"- gh pr merge 직전 hook\n- PR 24 개 중 22 개\""}}'
t '- abc1234' '{"tool_input":{"command":"gh pr merge --squash --delete-branch --subject \"chore: 12 건\" --body \"gh pr merge 24\" --match-head-commit abc1234"}}'
t '8 -' '{"tool_input": {"command": "gh pr merge https://github.com/o/r/pull/8 --squash"}}'
t '12 x' '{"tool_input":{"command":"cd ../wt && gh pr merge 12 --squash --match-head-commit=x && echo \"gh pr merge 99\""}}'
t '12 -' '{"tool_input":{"command":"gh pr merge 12\t--squash"}}'
t '12 -' '{"tool_input":{"command":"gh pr merge 12 --body '"'"'a 99 b'"'"' --squash"}}'
t deny '{"tool_input":{"command":"gh pr merge --squash *"}}'
t deny '{"tool_input":{"command":"gh pr merge feat/GH-9 --squash"}}'
t deny '{"tool_input":{"command":"gh pr merge --squash -R other/repo 12"}}'
t deny '{"tool_input":{"command":"gh pr merge --squash --repo=other/repo 12"}}'
t deny '{"tool_input":{"command":"gh pr merge --squash 12 13"}}'
t '12 abcdef0' '{"tool_input":{"command":"gh pr merge --squash 12 --delete-branch --match-head-commit abcdef0 --subject \\"x\\""}}'
t deny '{"tool_input":{}}'
# 모든 Bash 명령에서 돈다 → merge 가 아닌 명령은 판정 없이 통과한다.
t none '{"tool_input":{"command":"gh pr view 12 --json mergeable"}}'
t none '{"tool_input":{"command":"git merge origin/main"}}'
t none '{"tool_input":{"command":"gh pr comment 12 --body \"gh pr merge 12 할 예정\""}}'
t none '{"tool_input":{"command":"cat > f <<'"'"'EOF'"'"'\ngh pr merge 12\nEOF"}}'
t none '{"tool_input":{"command":"echo \"닫히지 않음"}}'
t '12 x' '{"tool_input":{"command":"H=$(gh pr view 12 -q .x); gh pr merge 12 --squash --match-head-commit x"}}'
t deny '{"tool_input":{"command":"gh -R o/r pr merge --squash 12"}}'
t deny '{"tool_input":{"command":"gh pr merge --squash 12 --body \"닫히지 않음"}}'
# 셸 문법·감싸기를 벗겨 안쪽 gh pr merge 를 찾는다
t '12 -' '{"tool_input":{"command":"if true; then gh pr merge --squash 12; fi"}}'
t '12 -' '{"tool_input":{"command":"env gh pr merge 12 --squash"}}'
t '12 -' '{"tool_input":{"command":"timeout 60 gh pr merge 12 --squash"}}'
# 인자는 찾은 단순 명령의 낱말에서 읽는다 → 주석·따옴표 안의 글자가 대상이 되지 않는다
t '12 -' '{"tool_input":{"command":"# gh pr merge 99 --match-head-commit aaa\ngh pr merge 12 --squash"}}'
t '12 -' '{"tool_input":{"command":"gh pr merge --squash 12 --subject \"x README\" --body y"}}'
t none '{"tool_input":{"command":"echo merge"}}'
t none '{"tool_input":{"command":"npm run merge-reports"}}'
# 허용 목록 밖의 merge, 다른 저장소 지정, 대상이 둘 이상이면 막는다
t deny '{"tool_input":{"command":"sh -c \"gh pr merge --squash 12\""}}'
t deny '{"tool_input":{"command":"$(echo gh) pr merge --squash 12"}}'
t deny '{"tool_input":{"command":"xargs gh pr merge"}}'
t deny '{"tool_input":{"command":"GH_REPO=o/r gh pr merge --squash 12"}}'
t deny '{"tool_input":{"command":"export GH_REPO=o/r; gh pr merge --squash 12"}}'
t deny '{"tool_input":{"command":"gh pr merge --squash 12 && gh pr merge --squash 13"}}'
t none '{"tool_input":{"command":"gh pr view 12 --json merge"}}'
# gh 에서 merge 글자가 보이면 gh pr merge 이거나 조회 하위 명령이어야 한다
t none '{"tool_input":{"command":"gh pr view 12 --json mergeable,mergeStateStatus"}}'
t none '{"tool_input":{"command":"gh pr list --search merged"}}'
t deny '{"tool_input":{"command":"gh api -X PUT repos/o/r/pulls/12/merge"}}'
t deny '{"tool_input":{"command":"gh api graphql -f query='"'"'mutation{mergePullRequest}'"'"'"}}'
t deny '{"tool_input":{"command":"m=merge; gh pr $m 12"}}'
t deny '{"tool_input":{"command":"gh pr $(echo merge) 12"}}'
# ${...} 안의 명령 치환은 해석하지 않으므로 merge 글자가 있으면 막는다
t deny '{"tool_input":{"command":"echo ${X:-$(gh pr merge --squash 12)}"}}'
t none '{"tool_input":{"command":"echo ${HOME}"}}'
# 글자를 쪼갠 merge: gh 의 하위 명령 자리에 확장이 있으면, 해석 실패에 gh 가 보이면 막는다
t deny '{"tool_input":{"command":"m=mer; gh pr ${m}ge 12"}}'
t deny '{"tool_input":{"command":"X=\"pr mer\"ge; gh $X 12"}}'
t deny '{"tool_input":{"command":"echo ${X:-$(gh pr mer\"\"ge 12)}"}}'
# merge 방식은 squash 뿐이다
t deny '{"tool_input":{"command":"gh pr merge 12"}}'
t none '{"tool_input":{"command":"gh pr view $N --json state"}}'
t none '{"tool_input":{"command":"echo ${X:-$(date)}"}}'
# TC#40 해석 실패의 gh 글자는 명령에서만 찾는다 → cwd·transcript_path 의 gh 는 보지 않는다
t none '{"session_id":"s","transcript_path":"/home/gh/.claude/x.jsonl","cwd":"E:\\x\\highway","tool_input":{"command":"echo ${X:-$(date)}"}}'
t none '{"cwd":"/w/highway","tool_input":{"command":"echo \"unclosed"}}'
t deny '{"cwd":"/w/highway","tool_input":{"command":"m=mer; gh pr ${m}ge 12"}}'
t none '{"cwd":"/w/a\nH","tool_input":{"command":"echo \"unclosed"}}'
t deny '{"cwd":"/w/other","tool_input":{"command":"echo ${X:-$(gh pr merge --squash 12)}"}}'
# 명령 해석기를 실행하지 못하면 막는다
x=$(mktemp -d) && cp "$g" "$(dirname "$g")/hook-lib.sh" "$x/"
printf '%s' '{"tool_input":{"command":"gh pr merge 12"}}' | sh "$x/merge-gate.sh" --parse >/dev/null 2>&1; rc=$?; rm -rf "$x"
[ $rc -eq 2 ] || { echo "FAIL(deny 기대) 해석기 없음 → $rc"; failed; }
# TC#42 리다이렉션 연산자·fd 번호·대상은 인자가 아니다
t '17 abc1234' '{"cwd":"/w","tool_input":{"command":"gh pr merge --squash 17 --match-head-commit abc1234 2>&1 | tail -2"}}'
t '17 abc1234' '{"tool_input":{"command":"gh pr merge --squash 17 --match-head-commit abc1234 2>/dev/null"}}'
t '17 abc1234' '{"tool_input":{"command":"gh pr merge --squash 17 --match-head-commit abc1234 2> /dev/null"}}'
t '17 abc1234' '{"tool_input":{"command":"gh pr merge --squash 17 --match-head-commit abc1234 > out.txt"}}'
t '17 abc1234' '{"tool_input":{"command":"gh pr merge --squash 17 --match-head-commit abc1234 >>log 2>&1"}}'
t '17 abc1234' '{"tool_input":{"command":"gh pr merge --squash 17 --match-head-commit abc1234 &>out.txt"}}'
t '17 abc1234' '{"tool_input":{"command":"gh pr merge --squash 17 --match-head-commit abc1234 </dev/null"}}'
t '17 -' '{"tool_input":{"command":"gh pr merge --squash 17 > 18"}}'
t '17 -' '{"tool_input":{"command":"gh pr merge --squash 17 2>18"}}'
# 연산자 뒤에 오는 인자는 대상 PR 이다 → &·| 를 명령 구분으로 읽어 대상이 다른 명령으로 넘어가지 않는다
t '17 -' '{"tool_input":{"command":"gh pr merge --squash &>/dev/null 17"}}'
t '17 -' '{"tool_input":{"command":"gh pr merge --squash >&2 17"}}'
t '17 -' '{"tool_input":{"command":"gh pr merge --squash >|out 17"}}'
t '17 -' '{"tool_input":{"command":"gh pr merge --squash >>out 17"}}'
# heredoc 앞의 fd 번호도 인자가 아니다
t '- -' '{"tool_input":{"command":"gh pr merge --squash 0<<EOF\nx\nEOF"}}'
t '0 -' '{"tool_input":{"command":"gh pr merge --squash '"'"'0'"'"'<<EOF\nx\nEOF"}}'
# 따옴표로 감싼 숫자는 fd 가 아니라 인자다 → 대상 PR 이 빠져 현재 브랜치 PR 로 판정되지 않는다
t '2 -' '{"tool_input":{"command":"gh pr merge --squash \"2\">x"}}'
t '2 -' '{"tool_input":{"command":"gh pr merge --squash '"'"'2'"'"'>x"}}'
t '2 -' '{"tool_input":{"command":"gh pr merge --squash \\2>x"}}'
t deny '{"tool_input":{"command":"gh pr merge --squash 17 \"2\">x"}}'
# 리다이렉션 대상 자리의 명령 치환은 명령이다
t '12 -' '{"tool_input":{"command":"echo > $(gh pr merge --squash 12)"}}'
t '12 -' '{"tool_input":{"command":"echo 2>\"$(gh pr merge --squash 12)\""}}'
# 대상 없이 끝난 리다이렉션이 다음 명령의 첫 낱말을 지우지 않는다
t '12 -' '{"tool_input":{"command":"echo > ; gh pr merge --squash 12"}}'
# here-string 은 데이터다
t none '{"tool_input":{"command":"cat <<< \"gh pr merge 12\""}}'
# TC#73 해석기의 낱말 경계와 확장 표시: 펼친 뒤 허용 목록 밖 플래그가 될 수 있는 낱말은 막는다
t deny '{"tool_input":{"command":"gh pr merge 17 --squash --match-head-commit abc1234 2> >(cat) --admin"}}'
t deny '{"tool_input":{"command":"gh pr merge 17 --squash --match-head-commit abc1234 < <(echo) --auto"}}'
t deny '{"tool_input":{"command":"gh pr merge 17 --squash --match-head-commit abc1234 } --admin"}}'
t deny '{"tool_input":{"command":"gh pr merge 17 --squash --match-head-commit abc1234 $X"}}'
t deny '{"tool_input":{"command":"gh pr merge 17 --squash --match-head-commit abc1234 -b $X"}}'
t deny '{"tool_input":{"command":"gh pr merge 17 --squash --match-head-commit abc1234 {--admin,}"}}'
t deny '{"tool_input":{"command":"gh pr {merge,x} 17 --squash"}}'
t deny '{"tool_input":{"command":"gh pr {mer,}ge 17 --squash"}}'
t deny '{"tool_input":{"command":"gh pr m?rge 17 --squash"}}'
t deny '{"tool_input":{"command":"gh p? merge 17 --squash"}}'
t deny '{"tool_input":{"command":"gh p? m?rge 17 --squash"}}'
t deny '{"tool_input":{"command":"gh alias $X"}}'
t deny '{"tool_input":{"command":"gh {pr,x} merge 17 --squash"}}'
t deny '{"tool_input":{"command":"f() { gh pr merge 17 --squash --admin; }; f"}}'
t deny '{"tool_input":{"command":"function f { gh pr merge 17 --squash --admin; }"}}'
t none '{"tool_input":{"command":"gh api repos/o/r/commits?per_page=5 --jq .[0].sha"}}'
t none '{"tool_input":{"command":"j() { gh pr view \"$1\" --json state; }; j 17"}}'
t none '{"tool_input":{"command":"time (gh pr view 17)"}}'
t deny '{"tool_input":{"command":"gh pr merge \"$N\" --squash"}}'
t deny '{"tool_input":{"command":"export $V; gh pr merge 17 --squash"}}'
t '17 abc1234' '{"tool_input":{"command":"gh pr merge 17 --squash --match-head-commit abc1234 2> >(cat)"}}'
t '17 abc1234' '{"tool_input":{"command":"gh pr merge 17 --squash --match-head-commit abc1234 -b \"$BODY\""}}'
t '17 abc1234' '{"tool_input":{"command":"gh pr merge 17 --squash --match-head-commit abc1234 --subject \"$(cat t)\""}}'
# TC#10 허용 목록 밖의 플래그는 막는다 → 브랜치 보호 우회(--admin)·판정과 merge 시점 분리(--auto) 등
for f in --admin --auto --disable-auto -m --merge -r --rebase -sd -- --unknown -x; do
  t deny "{\"tool_input\":{\"command\":\"gh pr merge 12 --squash $f --match-head-commit abc1234\"}}"
done
# TC#11 허용 플래그만 붙인 형태는 통과하고, 값 자리의 낱말은 플래그로 보지 않는다
t '12 abc1234' '{"tool_input":{"command":"gh pr merge 12 -s -d --match-head-commit abc1234"}}'
t '12 abc1234' '{"tool_input":{"command":"gh pr merge 12 --squash --delete-branch --match-head-commit=abc1234 --subject=x --body=y --body-file=f --author-email=a@b"}}'
t '12 abc1234' '{"tool_input":{"command":"gh pr merge 12 --squash -t x -b y -F f -A a@b --match-head-commit abc1234"}}'
t '12 abc1234' '{"tool_input":{"command":"gh pr merge 12 --squash --body \"--admin\" --subject --auto --match-head-commit abc1234"}}'
# TC#12 merge 방식은 squash 뿐이다
t deny '{"tool_input":{"command":"gh pr merge 12 --delete-branch --match-head-commit abc1234"}}'
# TC#98 gh stack merge 는 번호 하나와 squash 만 받는다 → 대상은 판정에서 GitHub 으로 정한다
t 'stack 12' '{"tool_input":{"command":"gh stack merge 12 --squash --yes"}}'
t 'stack 12' '{"tool_input":{"command":"gh stack merge 12 --squash -y"}}'
t 'stack 12' '{"tool_input":{"command":"gh stack merge 12 --merge-method squash --yes"}}'
t 'stack 12' '{"tool_input":{"command":"gh stack merge 12 --merge-method=squash"}}'
t 'stack 12' '{"tool_input":{"command":"gh stack merge --squash 12"}}'
for c in 'gh stack merge 12' 'gh stack merge 12 --merge' 'gh stack merge 12 --rebase' 'gh stack merge 12 --merge-method rebase' 'gh stack merge 12 --merge-method=merge' \
  'gh stack merge 12 --squash -R o/r' 'gh stack merge 12 --squash --repo=o/r' 'gh stack merge 12 --squash --admin' 'gh stack merge 12 --squash -sy' 'gh stack merge --squash --yes' \
  'gh stack merge 12 13 --squash' 'gh stack merge x --squash' 'gh stack merge $N --squash' 'gh stack merge \"$N\" --squash' 'gh stack merge 12 --squash --merge-method' \
  'GH_REPO=o/r gh stack merge 12 --squash' 'export $V; gh stack merge 12 --squash' 'gh stack merge 12 --squash && gh pr merge 13 --squash' 'gh stack merge 12 --squash; gh stack merge 14 --squash' \
  'gh stack $(echo merge) 12 --squash' 'gh stack m?rge 12 --squash'; do
  t deny "{\"tool_input\":{\"command\":\"$c\"}}"
done
t none '{"tool_input":{"command":"gh stack view --json"}}'
t none '{"tool_input":{"command":"gh stack submit --auto"}}'
t none '{"tool_input":{"command":"gh stack link 10 11"}}'
[ $fail -eq 0 ] && echo PASS || exit 1

# 판정: gh 를 흉내 내는 stub 을 PATH 앞에 둔다. 코멘트 jq 필터는 실제 gh 의 jq 로 돌린다 → gh 인증이 없으면 실패로 끝낸다.
real=$(command -v gh) || { echo "FAIL 판정: gh 없음 → 판정을 검사하지 못함"; exit 1; }
"$real" auth status >/dev/null 2>&1 || { echo "FAIL 판정: gh 미인증 → 판정을 검사하지 못함"; exit 1; }
r=$(mktemp -d); trap 'rm -rf "$r"' EXIT
mkdir -p "$r/bin" "$r/repo"
cat > "$r/bin/gh" <<'GH'
#!/bin/sh
# FX 가 있으면 PR·스택·코멘트·CI 를 그 디렉터리의 파일에서 읽는다 (스택 판정용)
if [ -n "$FX" ]; then
  case "$1 $2" in "pr checks") [ -f "$FX/checks-$3" ] && exit "$(cat "$FX/checks-$3")"; exit 0 ;; esac
  case "$2" in
    */stacks/*) f="$FX/stack-${2##*/}.json"; [ -f "$f" ] || exit 1; exec "$REAL_GH" api --cache 24h rate_limit --jq "$(cat "$f") as \$d | \$d | $4" ;;
    */issues/*/comments) n=${2%/comments}; n=${n##*/}; f="$FX/comments-$n.json"; [ -f "$f" ] || f="$FX/none.json"; exec "$REAL_GH" api --cache 24h rate_limit --jq "$(cat "$f") as \$d | \$d | $5" ;;
    */pulls/*/*) ;;
    */pulls/*) f="$FX/pull-${2##*/}.json"; [ -f "$f" ] || exit 1; exec "$REAL_GH" api --cache 24h rate_limit --jq "$(cat "$f") as \$d | \$d | $4" ;;
  esac
fi
case "$1 $2" in
  "pr view") echo "12 abc1234def ${FAKE_AUTHOR:-me}" ;;
  "pr checks") exit "${FAKE_CHECKS:-0}" ;;
  "api user") echo me ;;
  api\ repos/*/pulls/*/commits) [ -z "$FAKE_COMMITS_FAIL" ] || exit 1; exec "$REAL_GH" api --cache 24h rate_limit --jq "$FAKE_COMMITS as \$d | \$d | $5" ;;
  api\ repos/*) exec "$REAL_GH" api --cache 24h rate_limit --jq "$FAKE_COMMENTS as \$d | \$d | $5" ;;
  *) echo "stub: 모르는 호출 $*" >&2; exit 1 ;;
esac
GH
chmod +x "$r/bin/gh"
(cd "$r/repo" && git init -q)
bot='user:{login:"claude[bot]",type:"Bot"},performed_via_github_app:{slug:"claude"}'
usr='user:{login:"me",type:"User"},performed_via_github_app:null'
oth='user:{login:"evil",type:"User"},performed_via_github_app:null'
ok='"HEAD: abc1234def\n## 개요\n## 🔴 Blocking (merge 전 수정 필수)\n\n없음.\n\n## 🟡 Should Fix\n### [S1] x\n"'
bl='"HEAD: abc1234def\n## 🔴 Blocking (merge 전 수정 필수)\n\n### [B1] 크래시\n"'
old='"HEAD: 0000000000\n## 🔴 Blocking\n\n없음.\n"'
j() { # 기대종료코드 모드(github|local) mh 코멘트들 [checks]
  rm -rf "$r/repo/.github"; [ "$2" = github ] && mkdir -p "$r/repo/.github/workflows" && : > "$r/repo/.github/workflows/claude-review.yml"
  got=$(cd "$r/repo" && printf '{"tool_input":{"command":"gh pr merge --squash 12 --match-head-commit %s"}}' "$3" |
    PATH="$r/bin:$PATH" REAL_GH="$real" FAKE_COMMENTS="[$4]" FAKE_CHECKS="${5:-0}" FAKE_AUTHOR="${A-}" FAKE_COMMITS="[${C-}]" FAKE_COMMITS_FAIL="${CF-}" sh "$g" 2>&1); rc=$?
  [ $rc -eq "$1" ] || { echo "FAIL 판정($1) $2 mh=$3 → $rc $got"; failed; }
}
j 0 github abc1234 "{$bot,body:$ok}"
j 2 github abc1234 "{$bot,body:$bl}"
j 0 github abc1234 "{$bot,body:$bl},{$bot,body:$ok}"
j 2 github abc1234 "{$usr,body:$ok}"
j 2 github abc1234 "{$bot,body:$old}"
j 2 github abc9999 "{$bot,body:$ok}"
j 2 github abc12 "{$bot,body:$ok}"
j 2 github abc1234 "{$bot,body:$ok}" 1
j 0 local abc1234 "{$usr,body:$ok}"
j 2 local abc1234 "{$usr,body:$bl},{$oth,body:$ok}"
quoted='"HEAD: abc1234def\n## 개요\n```md\n## 🔴 Blocking (merge 전 수정 필수)\n없음.\n```\n## 🔴 Blocking (merge 전 수정 필수)\n### [B1] 실제 지적\n"'
j 2 github abc1234 "{$bot,body:$quoted}"
nobl='"HEAD: abc1234def\n## 개요\n- x\n"'
j 2 github abc1234 "{$bot,body:$nobl}"
# Dependabot PR: 작성자 app/dependabot, 커밋 조회 결과를 C 로 준다
A=app/dependabot
db='author:{login:"dependabot[bot]"},committer:{login:"web-flow"},commit:{verification:{verified:true},message:'
tail='\n...\n\nSigned-off-by: dependabot[bot] <support@github.com>"}'
grp() { # update-type 줄 하나짜리 그룹 커밋
  C="{$db\"Bumps the github-actions group with 1 update.\n\nUpdates \`a/b\` from 1.0.269 to 1.0.271\n\n---\nupdated-dependencies:\n- dependency-name: a/b\n  dependency-version: 1.0.271\n  dependency-type: direct:production\n  update-type: $1\n  dependency-group: github-actions$tail}"
}
ind() { # update-type 없는 커밋. $1 본문 버전 줄, $2 메타데이터 항목들
  C="{$db\"$1\n\n---\nupdated-dependencies:\n$2$tail}"
}
fu='- dependency-name: fast-uri\n  dependency-version: 3.1.9\n  dependency-type: indirect'
dj() { # 기대종료코드 [사유에 들어 있어야 할 글자]
  j "$1" github abc1234 "{$usr,body:$ok}"
  [ -z "${2-}" ] || case "$got" in *"$2"*) ;; *) echo "FAIL 사유에 '$2' 없음 → $got"; failed ;; esac
}
# TC#23 Dependabot 이 아닌 커밋(작성자·서명)이 있으면 막고 recreate 를 안내한다
grp version-update:semver-patch; C="$C,{author:{login:\"me\"},committer:{login:\"web-flow\"},commit:{verification:{verified:true},message:\"Merge branch main\"}}"; dj 2 recreate
C="{author:null,committer:{login:\"web-flow\"},commit:{verification:{verified:true},message:\"x\"}}"; dj 2 recreate
C="{author:{login:\"dependabot[bot]\"},committer:{login:\"web-flow\"},commit:{verification:{verified:false},message:\"x\"}}"; dj 2 recreate
# TC#74 committer 가 web-flow 가 아니면 작성자·서명이 맞아도 Dependabot 커밋이 아니다
grp version-update:semver-patch; C=$(printf '%s' "$C" | sed 's/committer:{login:"web-flow"}/committer:{login:"me"}/'); dj 2 recreate
grp version-update:semver-patch; C=$(printf '%s' "$C" | sed 's/committer:{login:"web-flow"}/committer:null/'); dj 2 recreate
C=""; dj 2
# TC#24 update-type 은 patch·minor 만 통과한다
grp version-update:semver-patch; dj 0
grp version-update:semver-minor; dj 0
grp version-update:semver-major; dj 2 patch
grp version-update:semver-weird; dj 2
C="{${db}\"Bump x from 1.0.0 to 1.0.1\n\nSigned-off-by: dependabot[bot] <support@github.com>\"}}"; dj 2 patch
ind 'Bumps the g group with 2 updates.\n\nUpdates `p` from 1.0.0 to 1.1.0\n\nUpdates `q` from 1.0.0 to 2.0.0' '- dependency-name: p\n  update-type: version-update:semver-minor\n- dependency-name: q\n  update-type: version-update:semver-major'; dj 2
grp version-update:semver-patch; g1=$C; grp version-update:semver-major; C="$g1,$C"; dj 2
ind 'Bumps [fast-uri](https://github.com/fastify/fast-uri) from 3.1.8 to 3.1.9.' ''; dj 2 patch
# TC#25 update-type 이 없으면 본문의 from A to B 의 첫 숫자 자리로 판정한다
ind 'Bumps [fast-uri](https://github.com/fastify/fast-uri) from 3.1.8 to 3.1.9.\n- [Release notes](https://github.com/fastify/fast-uri/releases)' "$fu"; dj 0
ind 'Bumps [vite](https://github.com/vitejs/vite/tree/HEAD/packages/vite) from 5.4.21 to 6.4.5.' '- dependency-name: vite\n  dependency-version: 6.4.5\n  dependency-type: direct:development'; dj 2 patch
two='- dependency-name: fast-uri\n  dependency-version: 3.1.9\n  dependency-type: indirect\n- dependency-name: fast-uri\n  dependency-version: 4.2.3\n  dependency-type: indirect'
ind 'Bumps  and [fast-uri](https://github.com/fastify/fast-uri). These dependencies needed to be updated together.\nUpdates `fast-uri` from 3.1.3 to 3.1.9\n\nUpdates `fast-uri` from 4.1.0 to 4.2.3' "$two"; dj 0
ind 'Bumps  and [fast-uri](https://github.com/fastify/fast-uri). These dependencies needed to be updated together.\nUpdates `fast-uri` from 3.1.3 to 3.1.9\n\nUpdates `fast-uri` from 4.1.0 to 5.0.0' "$two"; dj 2
ind 'Bumps [fast-uri](https://github.com/fastify/fast-uri) from main to dev.' "$fu"; dj 2
ind 'Bumps [other](https://example.com) from 3.1.8 to 3.1.9.' "$fu"; dj 2
ind 'Bumps [fast-uri](https://github.com/fastify/fast-uri) from v3.1.8 to v3.2.0.' "$fu"; dj 0
# TC#26 Dependabot PR 은 github 방식에서도 세션 계정 요약을 인정한다. 다른 계정 요약·Blocking 은 그대로 막는다
grp version-update:semver-minor
j 0 github abc1234 "{$bot,body:$ok}"
j 2 github abc1234 "{$oth,body:$ok}"
j 2 github abc1234 "{$usr,body:$bl}"
j 0 local abc1234 "{$usr,body:$ok}"
A=; C=; j 2 github abc1234 "{$usr,body:$ok}"
# TC#27 Dependabot 판정 조회가 실패하면 막는다
A=app/dependabot; grp version-update:semver-minor; CF=1; dj 2; CF=; A=; C=
# TC#99 gh stack merge 는 merge 될 PR(스택 아래부터 대상까지) 마다 CI·현재 head 요약·Blocking 을 판정한다
fx="$r/fx"
pull() { # 번호 스택 위치 [상태 merged_at 작성자]
  st="{number:7,position:$2}"; [ "$2" = - ] && st=null
  printf '{"number":%s,"state":"%s","merged_at":%s,"head":{"sha":"sha%s000"},"user":{"login":"%s"},"stack":%s}' "$1" "${3:-open}" "${4:-null}" "$1" "${5:-me}" "$(printf '%s' "$st" | sed 's/number/"number"/; s/position/"position"/')" > "$fx/pull-$1.json"
}
stack() { # 스택번호 PR번호들(아래부터)
  s="$1"; shift; l=""; for m in "$@"; do l="$l${l:+,}{\"number\":$m}"; done
  printf '{"number":%s,"pull_requests":[%s]}' "$s" "$l" > "$fx/stack-$s.json"
}
okc() { printf '[{%s,body:"HEAD: sha%s000\n## 🔴 Blocking (merge 전 수정 필수)\n\n없음.\n"}]' "$bot" "$1" > "$fx/comments-$1.json"; }
blc() { printf '[{%s,body:"HEAD: sha%s000\n## 🔴 Blocking (merge 전 수정 필수)\n\n### [B1] x\n"}]' "$bot" "$1" > "$fx/comments-$1.json"; }
base() { rm -rf "$fx"; mkdir -p "$fx"; echo '[]' > "$fx/none.json"; stack 7 11 12 13; pull 11 1; pull 12 2; pull 13 3; okc 11; okc 12; okc 13; }
sj() { # 기대종료코드 대상번호 설명
  rm -rf "$r/repo/.github"; mkdir -p "$r/repo/.github/workflows"; : > "$r/repo/.github/workflows/claude-review.yml"
  got=$(cd "$r/repo" && printf '{"tool_input":{"command":"gh stack merge %s --squash --yes"}}' "$2" |
    PATH="$r/bin:$PATH" REAL_GH="$real" FX="$fx" sh "$g" 2>&1); rc=$?
  [ $rc -eq "$1" ] || { echo "FAIL TC#99($1) $3 → $rc $got"; failed; }
}
base; sj 0 12 "아래 PR 11 과 대상 12 모두 통과"
base; blc 11; sj 2 12 "아래 PR 의 Blocking"
base; echo 1 > "$fx/checks-11"; sj 2 12 "아래 PR 의 CI 실패"
base; rm "$fx/comments-11.json"; sj 2 12 "아래 PR 의 요약 없음"
base; blc 12; sj 2 12 "대상 PR 의 Blocking"
base; blc 13; echo 1 > "$fx/checks-13"; sj 0 12 "대상 위 PR 은 보지 않음"
base; pull 12 -; sj 2 12 "스택에 없는 PR"
base; rm "$fx"/pull-*.json; pull 11 1; pull 12 2; pull 13 3; mv "$fx/pull-12.json" "$fx/p12"; mv "$fx/stack-7.json" "$fx/s7"; sj 2 12 "PR·스택 조회 실패"
base; rm "$fx/pull-7.json" 2>/dev/null; sj 0 7 "스택 번호 → 스택 전부 통과"
base; blc 13; sj 2 7 "스택 번호 → 맨 위 PR 의 Blocking"
base; pull 11 1 closed '"2026-11-20T00:00:00Z"'; rm "$fx/comments-11.json"; sj 0 12 "merge 된 PR 은 빼고 판정"
base; pull 11 1 closed; sj 2 12 "닫힌 PR 이 대상에 있음"
base; pull 11 1 open null 'dependabot[bot]'; sj 2 12 "Dependabot 작성 PR 이 대상에 있음"
base; printf '{"number":8,"pull_requests":[]}' > "$fx/stack-8.json"; sj 2 8 "PR 이 없는 스택"
base; rm "$fx/pull-11.json"; sj 2 12 "스택 아래 PR 조회 실패"
base; stack 7 12 11 13; sj 2 12 "스택 순서가 position 과 어긋남"
base; pull 11 1 open null 'dependabot[bot]'; : > "$r/repo/dependabott"; sj 2 12 "작성자 글자가 저장소 파일 이름으로 펼쳐지지 않음"; rm -f "$r/repo/dependabott"
# TC#130 merge 방식은 저장소 CLAUDE.md 의 머지 방식 줄 하나다 → 그 방식의 플래그만 받는다
mr="$r/method"; rm -rf "$mr"; mkdir -p "$mr" && git -C "$mr" init -q || { echo "FAIL TC#130 저장소 준비"; exit 1; }
tm() { # CLAUDE.md 내용(- 면 파일 없음) 기대값 명령
  rm -f "$mr/CLAUDE.md"; [ "$1" = - ] || printf '%b' "$1" > "$mr/CLAUDE.md"
  got=$(cd "$mr" && printf '{"tool_input":{"command":"%s"}}' "$3" | sh "$g" --parse 2>&1); rc=$?
  if [ "$2" = deny ]; then [ $rc -eq 2 ] || { echo "FAIL TC#130(deny 기대) [$1] $3 → $got"; failed; }
  else [ $rc -eq 0 ] && [ "$got" = "$2" ] || { echo "FAIL TC#130($2) [$1] $3 → $rc $got"; failed; }; fi
}
rb='## GIT\n\n- 머지 방식: `rebase` → 설명\n'
tm "$rb" '12 -' 'gh pr merge 12 --rebase'
tm "$rb" '12 abc1234' 'gh pr merge 12 -r -d --match-head-commit abc1234'
tm "$rb" 'stack 12' 'gh stack merge 12 --rebase --yes'
tm "$rb" 'stack 12' 'gh stack merge 12 --merge-method rebase'
tm "$rb" 'stack 12' 'gh stack merge 12 --merge-method=rebase'
for c in 'gh pr merge 12 --squash' 'gh pr merge 12 -s' 'gh pr merge 12 --merge' 'gh pr merge 12' 'gh pr merge 12 --rebase --squash' 'gh stack merge 12 --squash' 'gh stack merge 12 --merge-method squash' 'gh stack merge 12'; do tm "$rb" deny "$c"; done
mc='- 머지 방식: `merge`\n'
tm "$mc" '12 -' 'gh pr merge 12 --merge'
tm "$mc" '12 -' 'gh pr merge 12 -m'
tm "$mc" 'stack 12' 'gh stack merge 12 --merge'
tm "$mc" deny 'gh pr merge 12 -s'
tm "$mc" deny 'gh pr merge 12 --rebase'
tm '- 머지 방식: `ff`\n' deny 'gh pr merge 12 --squash'
tm '- 머지 방식: `ff`\n' deny 'gh pr merge 12 -s'
tm '- 머지 방식: `squash`\n- 머지 방식: `rebase`\n' deny 'gh pr merge 12 --rebase'
tm '- 머지 방식: `squash`\n' '12 -' 'gh pr merge 12 --squash'
tm '## GIT\n' '12 -' 'gh pr merge 12 --squash'
tm - '12 -' 'gh pr merge 12 --squash'
tm - deny 'gh pr merge 12 --rebase'
tm "$rb" none 'gh pr view 12 --json mergeable'
# TC#142 스킬이 지시하는 gh pr merge 명령은 allow 의 접두 규칙(gh pr merge --<방식>)으로 시작한다 → dontAsk 에서 거부되지 않는다
sk="$(dirname "$0")/../plugins/adk/skills"
n=0
for c in $(grep -rhoE '`gh pr merge [^`]*`' "$sk" --include=*.md | tr ' ' ''); do
  n=$((n + 1)); c=$(printf '%s' "$c" | tr '' ' ')
  case "$c" in '`gh pr merge --'*) ;; *) echo "FAIL TC#142 allow 접두와 맞지 않는 merge 명령: $c"; failed ;; esac
done
[ "$n" -gt 0 ] || { echo "FAIL TC#142 스킬에서 merge 명령을 찾지 못함"; failed; }
[ $fail -eq 0 ] && echo PASS-판정 || exit 1
