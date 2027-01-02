#!/bin/sh
# 작업별 규칙 문서 주입 hook 과 그 등록을 검사한다.
. "$(dirname "$0")/git-env.sh"
. "$(dirname "$0")/fail-fast.sh"
A=$(cd "$(dirname "$0")/.." && pwd)
T=$A/plugins/adk/template
fail=0
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
mkdir -p "$d/tmp" "$d/proj/.claude/guides" "$d/proj/.claude/hooks"
cp "$T/.claude/hooks/guide.sh" "$d/proj/.claude/hooks/" 2>/dev/null
printf '첫 줄 "따옴표" \\ 역슬래시\n\t탭 둘째 줄\n' > "$d/proj/.claude/guides/commit.md"
printf 'merge 문서\n' > "$d/proj/.claude/guides/merge.md"
py=$(command -v python3 || command -v python) || { echo "FAIL 준비: python 없음"; exit 1; }
run() { # 인자 입력JSON → out, rc
  out=$(printf '%s' "$2" | TMPDIR="$d/tmp" CLAUDE_PROJECT_DIR="$d/proj" sh "$d/proj/.claude/hooks/guide.sh" $1 2>"$d/err"); rc=$?
}
ctx() { printf '%s' "$out" | PYTHONIOENCODING=utf-8 "$py" -c 'import json,sys; o=json.load(sys.stdin)["hookSpecificOutput"]; assert o["hookEventName"]=="PreToolUse"; sys.stdout.write(o["additionalContext"])' 2>&1; }
in1='{"session_id":"s1","tool_name":"Bash","tool_input":{"command":"git commit -m x"}}'
ng() { echo "FAIL $1: rc=$rc out=$out $(cat "$d/err")"; failed; }

# TC#176 첫 호출은 문서를 그대로 넣고 두 번째는 넣지 않는다
run commit "$in1"
[ "$rc" = 0 ] && [ "$(ctx | tr -d '\r')" = "$(cat "$d/proj/.claude/guides/commit.md")" ] || ng "TC#176 첫 호출"
run commit "$in1"
[ "$rc" = 0 ] && [ -z "$out" ] || ng "TC#176 두 번째 호출"
# TC#176 다른 문서·다른 세션·서브에이전트는 따로 센다
run merge '{"session_id":"s1","tool_input":{"command":"gh pr merge 1"}}'; [ -n "$out" ] || ng "TC#176 다른 문서"
run commit '{"session_id":"s2","tool_input":{"command":"git commit"}}'; [ -n "$out" ] || ng "TC#176 다른 세션"
run commit '{"session_id":"s1","agent_id":"a7","tool_input":{"command":"git commit"}}'; [ -n "$out" ] || ng "TC#176 서브에이전트"
run commit "$in1"; [ -z "$out" ] || ng "TC#176 서브에이전트 뒤 main"
# 명령 안의 글자는 세션 ID 로 읽지 않는다
run commit '{"session_id":"s1","tool_input":{"command":"git commit -m \"session_id\":\"s9\""}}'; [ -z "$out" ] || ng "TC#176 명령 안의 session_id"
# NFR#1 상태는 작업 트리 밖
[ -z "$(find "$d/proj" -type f -newer "$d/proj/.claude/guides/merge.md")" ] || ng "TC#176 작업 트리에 상태 파일"

# TC#177 압축 뒤에는 그 세션만 다시 넣는다
run reset '{"session_id":"s1","source":"compact"}'; [ "$rc" = 0 ] && [ -z "$out" ] || ng "TC#177 reset"
run commit "$in1"; [ -n "$out" ] || ng "TC#177 압축 뒤"
run commit '{"session_id":"s2","tool_input":{"command":"git commit"}}'; [ -z "$out" ] || ng "TC#177 다른 세션 유지"

# TC#178 문서가 없거나 입력을 읽지 못하면 막지 않고 알린다
run pr '{"session_id":"s1","tool_input":{"command":"gh pr create"}}'; [ "$rc" = 0 ] && case $(ctx) in *"pr.md"*"넣지 못"*) true ;; *) false ;; esac || ng "TC#178 문서 없음"
run commit ''; [ "$rc" = 0 ] && case $(ctx) in *"넣지 못"*) true ;; *) false ;; esac || ng "TC#178 빈 입력"
run commit '{"session_id":"../x","tool_input":{}}'; [ "$rc" = 0 ] && case $(ctx) in *"넣지 못"*) true ;; *) false ;; esac || ng "TC#178 쓸 수 없는 세션 ID"
run reset ''; [ "$rc" = 0 ] || ng "TC#178 reset 빈 입력"

# TC#182 if 조건 없이 불려도 명령에 그 작업의 글자가 없으면 넣지 않고 표시도 남기지 않는다
other='{"session_id":"s3","tool_input":{"command":"python - <<EOF\\nEOF"}}'
for n in commit pr merge; do run $n "$other"; [ "$rc" = 0 ] && [ -z "$out" ] || ng "TC#182 $n 해당 없는 명령"; done
run commit '{"session_id":"s3","tool_input":{"command":"git -C x commit -m y"}}'; [ -n "$out" ] || ng "TC#182 그 뒤의 커밋"
run merge '{"session_id":"s3","tool_input":{"command":"x=$(date); gh stack merge 3 --squash"}}'; [ -n "$out" ] || ng "TC#182 스택 merge"
run pr '{"session_id":"s3","tool_input":{"command":"gh stack merge 3 --squash"}}'; [ -n "$out" ] || ng "TC#182 스택 merge 의 pr 문서"

# TC#179 등록과 문서의 짝
(cd "$A" && "$py" - <<'PY') || { echo "FAIL TC#179"; failed; }
import json, os, re, sys
bad = []
want = {"commit": ["Bash(git commit*)", "Bash(git * commit*)"], "pr": ["Bash(gh pr create*)", "Bash(gh stack merge*)"], "merge": ["Bash(gh pr merge*)", "Bash(gh stack merge*)"]}
for root in ("plugins/adk/template", "."):
    s = json.load(open(os.path.join(root, ".claude/settings.json"), encoding="utf-8"))
    got = {}
    for g in s["hooks"]["PreToolUse"]:
        for h in g["hooks"]:
            m = re.search(r'guide\.sh"? (\w+)$', h["command"])
            if m:
                got.setdefault(m.group(1), []).append(h.get("if"))
                if "onFailure" in h: bad.append(root + ": guide hook 에 onFailure")
    if got != want: bad.append(f"{root}: 등록 {got}")
    starts = [(g.get("matcher"), h["command"]) for g in s["hooks"]["SessionStart"] for h in g["hooks"]]
    if not any(m == "compact" and c.endswith('guide.sh" reset') for m, c in starts): bad.append(root + ": compact reset 없음")
    md = open(os.path.join(root, "CLAUDE.md"), encoding="utf-8").read()
    for n in want:
        p = f".claude/guides/{n}.md"
        if not os.path.isfile(os.path.join(root, p)): bad.append(f"{root}: {p} 없음")
        if p not in md: bad.append(f"{root}: CLAUDE.md 에 {p} 없음")
    for n, words in {"commit": ["--no-verify", "hooksPath", "막지 못하는 범위"], "merge": ["--admin", "gh stack merge", "막지 못하는 범위"], "pr": ["gh stack", "재리뷰"]}.items():
        p = os.path.join(root, f".claude/guides/{n}.md")
        body = open(p, encoding="utf-8").read() if os.path.isfile(p) else ""
        bad += [f"{root}: {n}.md 에 옮긴 규칙 '{w}' 없음" for w in words if w not in body]
if "guides" not in open("plugins/adk/skills/init/update.md", encoding="utf-8").read():
    bad.append("update.md 에 옮겨진 절 처리 없음")
for f in ("hooks/guide.sh", "hooks/commit-gate.sh", "hooks/merge-gate.sh", "guides/commit.md", "guides/merge.md", "guides/pr.md"):
    a, b = (open(os.path.join(r, ".claude", f), "rb").read().replace(b"\r\n", b"\n") for r in ("plugins/adk/template", "."))
    if a != b: bad.append("adk 사본이 다름: " + f)
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY

# TC#179 게이트의 거부 메시지가 문서를 가리킨다
git init -q "$d/repo"
for x in 'commit-gate|git commit -n -m x|commit' 'merge-gate|gh pr merge 1 --squash --admin|merge'; do
  g=${x%%|*}; r=${x#*|}
  msg=$(cd "$d/repo" && printf '{"tool_input":{"command":"%s"}}' "${r%|*}" | sh "$T/.claude/hooks/$g.sh" 2>&1); rc=$?
  case $rc$msg in 2*".claude/guides/${r##*|}.md"*) ;; *) out=$msg; ng "TC#179 $g 거부 메시지" ;; esac
done

[ "$fail" = 0 ] && echo PASS
exit "$fail"
