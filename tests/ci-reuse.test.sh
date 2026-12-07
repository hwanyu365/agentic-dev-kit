#!/bin/sh
# 템플릿 .github/ci-reuse.sh 의 재사용 판정과, 그 판정을 쓰는 workflow 연결.
. "$(dirname "$0")/git-env.sh"
. "$(dirname "$0")/fail-fast.sh"
root=$(cd "$(dirname "$0")/.." && pwd)
s=$root/plugins/adk/template/.github/ci-reuse.sh
fail=0
r=$(mktemp -d); trap 'rm -rf "$r"' EXIT
mkdir -p "$r/bin" "$r/fx"
git init -q "$r/repo" && git -C "$r/repo" commit -q --allow-empty -m c || exit 1
sha=$(git -C "$r/repo" rev-parse HEAD); tree=$(git -C "$r/repo" rev-parse "HEAD^{tree}")

# gh 는 경로마다 FX 의 파일을 낸다. 파일이 없으면 조회 오류로 끝난다.
cat > "$r/bin/gh" <<'GH'
#!/bin/sh
[ "$1" = api ] || exit 1
k=$(printf '%s' "$2" | sed 's#^repos/o/r/##; s#[/?=&]#_#g')
[ -f "$FX/$k" ] || exit 1
cat "$FX/$k"
GH
chmod +x "$r/bin/gh"

fx() { # 경로 내용
  printf '%s' "$2" > "$r/fx/$(printf '%s' "$1" | sed 's#[/?=&]#_#g')"
}
pulls() { fx "commits/$sha/pulls" "$1"; }
tree_of() { fx "git/commits/$1" "$2"; }
runs() { fx "commits/$1/check-runs?check_name=test" "$2"; }

# 기대 run 값, 이벤트, 설명
c() {
  : > "$r/out"
  got=$(cd "$r/repo" && PATH="$r/bin:$PATH" FX="$r/fx" GITHUB_EVENT_NAME="$2" GITHUB_REPOSITORY=o/r GITHUB_SHA="$sha" GITHUB_OUTPUT="$r/out" sh "$s" test 2>&1)
  rc=$?
  [ $rc -eq 0 ] && grep -qx "run=$1" "$r/out" || { echo "FAIL TC#143 $3: run=$1 기대 → rc=$rc out=$(cat "$r/out") $got"; failed; }
}
reset() { rm -f "$r/fx/"*; }

H=1111111111111111111111111111111111111111
ok="github-actions	success"

# TC#143 merge 된 PR head 트리 같음 + Actions check 성공 → 재사용
reset; pulls "2026-12-08T00:00:00Z	$H"; tree_of "$H" "$tree"; runs "$H" "$ok"
c false push "PR head 재사용"
case $got in *"::notice::$H "*) ;; *) echo "FAIL TC#143 재사용 근거(PR head)를 notice 로 남기지 않음: $got"; failed ;; esac
# TC#143 자신의 check 성공 → 재사용 (태그 push)
reset; pulls ""; tree_of "$sha" "$tree"; runs "$sha" "$ok"
c false push "자신 재사용"
# TC#143 PR 이벤트는 항상 돈다
c true pull_request "PR 이벤트"
# TC#143 트리 다름
reset; pulls "2026-12-08T00:00:00Z	$H"; tree_of "$H" 2222222222222222222222222222222222222222; runs "$H" "$ok"
c true push "트리 다름"
# TC#143 merge 되지 않은 PR head 는 후보가 아님
reset; pulls "	$H"; tree_of "$H" "$tree"; runs "$H" "$ok"
c true push "merge 안 된 PR"
# TC#143 check 실패·진행 중·없음·다른 앱·같은 이름 중 하나 실패
for v in "github-actions	failure" "github-actions	" "" "evil-app	success" "$ok
github-actions	failure"; do
  reset; pulls "2026-12-08T00:00:00Z	$H"; tree_of "$H" "$tree"; runs "$H" "$v"
  c true push "check: $(printf '%s' "$v" | tr '\t\n' ':|')"
done
# TC#143 조회 오류 → 돈다
reset; tree_of "$H" "$tree"; runs "$H" "$ok"
c true push "pulls 조회 오류"
reset; pulls "2026-12-08T00:00:00Z	$H"; runs "$H" "$ok"
c true push "트리 조회 오류"
reset; pulls "2026-12-08T00:00:00Z	$H"; tree_of "$H" "$tree"
c true push "check 조회 오류"
# TC#143 check 이름 인자가 없으면 돈다
reset; pulls "2026-12-08T00:00:00Z	$H"; tree_of "$H" "$tree"; runs "$H" "$ok"
: > "$r/out"
(cd "$r/repo" && PATH="$r/bin:$PATH" FX="$r/fx" GITHUB_EVENT_NAME=push GITHUB_REPOSITORY=o/r GITHUB_SHA="$sha" GITHUB_OUTPUT="$r/out" sh "$s" >/dev/null 2>&1)
grep -qx 'run=true' "$r/out" || { echo "FAIL TC#143 이름 없음 → run=true 기대"; failed; }

# TC#144 workflow 연결: 재사용 출력으로 검사가 건너뛰고, 필수 check 이름은 그대로다
PYTHONIOENCODING=utf-8 python3 - "$root" <<'PY' || failed
import sys, yaml
root = sys.argv[1]
bad = []
def load(p):
    with open(f"{root}/{p}", encoding="utf-8") as f:
        return yaml.safe_load(f)
t = load(".github/workflows/test.yml")
j = t["jobs"]
if "reuse" not in j: bad.append("test.yml: reuse job 없음")
else:
    steps = " ".join(str(s.get("run", "")) for s in j["reuse"]["steps"])
    if "ci-reuse.sh test" not in steps: bad.append("test.yml: reuse 가 ci-reuse.sh test 를 부르지 않음")
for n in ("checks", "sh", "mutation", "runtime"):
    x = j.get(n, {})
    if "reuse" not in (x.get("needs") or []) or str(x.get("if", "")) != "needs.reuse.outputs.run != 'false'":
        bad.append(f"test.yml: {n} 가 reuse 출력이 false 일 때만 건너뛰지 않음")
tj = j.get("test", {})
if "reuse" not in (tj.get("needs") or []): bad.append("test.yml: test 가 reuse 를 기다리지 않음")
# 집계 step 을 실제로 돌려 건너뜀을 받는 조건을 고정한다
import subprocess, os
st = [s for s in tj.get("steps", []) if "run" in s]
if len(st) != 1: bad.append("test.yml: test 의 집계 step 이 하나가 아님")
else:
    for want, ev, reuse, run, r in (
        (0, "pull_request", "success", "true", "success success success success success"),
        (0, "push", "success", "false", "success skipped skipped skipped skipped"),
        (1, "pull_request", "success", "false", "success skipped skipped skipped skipped"),
        (1, "push", "success", "true", "success skipped success success success"),
        (1, "push", "success", "", "success skipped skipped skipped skipped"),
        (1, "push", "failure", "false", "failure skipped skipped skipped skipped"),
        (1, "push", "success", "false", "success skipped failure skipped skipped"),
        (1, "push", "success", "false", "success cancelled skipped skipped skipped"),
        (1, "pull_request", "success", "true", "success success failure success success"),
    ):
        env = dict(os.environ, R=r, REUSE=reuse, RUN=run, EV=ev)
        got = subprocess.run(["sh", "-c", st[0]["run"]], env=env, capture_output=True).returncode
        if (got == 0) != (want == 0): bad.append(f"test.yml: 집계 {ev} reuse={reuse} run={run!r} [{r}] → {got} (기대 {want})")
for p, name in ((".github/workflows/ci.yml", "verify"), (".github/workflows/release.yml", "release")):
    w = load(f"plugins/adk/template/{p}")
    job = w["jobs"].get(name)
    if job is None: bad.append(f"{p}: {name} job 없음"); continue
    steps = job["steps"]
    ids = [i for i, s in enumerate(steps) if s.get("id") == "reuse"]
    if not ids or "ci-reuse.sh verify" not in str(steps[ids[0]].get("run")):
        bad.append(f"{p}: reuse step 이 ci-reuse.sh verify 를 부르지 않음"); continue
    v = [s for s in steps if "{{VERIFY_CMD}}" in str(s.get("run", ""))]
    if not v or any(str(s.get("if", "")) != "steps.reuse.outputs.run != 'false'" for s in v):
        bad.append(f"{p}: 검증 명령 step 이 reuse 출력이 false 일 때만 건너뛰지 않음")
    if any(s.get("if") for s in steps if "RELEASE_CMD" in str(s.get("run", "")) or "gh release" in str(s.get("run", ""))):
        bad.append(f"{p}: 배포 step 이 건너뛰어짐")
# TC#156 재사용으로 건너뛸 수 있는 job 의 아래 job 은 상태 함수를 명시한다 → 암묵 success() 는 위쪽 skipped 로 거짓이 된다
b156 = []
skippable = {n for n, x in j.items() if "needs.reuse.outputs.run" in str(x.get("if", ""))}
def needs(n):
    v = j.get(n, {}).get("needs") or []
    return [v] if isinstance(v, str) else v
def ups(n, seen):
    for u in needs(n):
        if u not in seen:
            seen.add(u); ups(u, seen)
    return seen
for n in j:
    if ups(n, set()) & skippable and not any(f in str(j[n].get("if", "")) for f in ("always()", "!cancelled()")):
        b156.append(f"test.yml: {n} 가 건너뛸 수 있는 job 아래인데 always()·!cancelled() 가 없음")
c = str(j.get("tag", {}).get("if", ""))
if not all(x in c for x in ("github.event_name == 'push'", "!cancelled()", "needs.test.result == 'success'")):
    b156.append(f"test.yml: tag 가 push 이고 test 성공일 때만 도는 조건이 아님: {c!r}")
for m in bad: print("FAIL TC#144", m)
for m in b156: print("FAIL TC#156", m)
sys.exit(1 if bad or b156 else 0)
PY

[ $fail -eq 0 ] && echo PASS || exit 1
