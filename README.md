# agentic-dev-kit

A project scaffold and procedure skills that make Claude Code agents develop with SDD (Spec-Driven Development) + TDD.
Steps the agent must not skip (a single verification command with a spec ↔ TC ↔ test traceability check inside it, read-only review, merge gate) are enforced with hooks and CI. The strictness is tuned per project maturity.

- Human: requirements, decisions, review
- Agent: spec, tests, implementation, verification, PR, release
- Mechanisms: spec-driven TDD, the same single verification command locally and in CI, per-project maturity and autonomy scope

Example adoption: [hwanyu365/argos](https://github.com/hwanyu365/argos) (Android + Firebase, v1.0.0)
Methodologies referenced and why they were adopted: [docs/benchmark.md](docs/benchmark.md)

## Installation

- If you don't have a GitHub SSH key, set `CLAUDE_CODE_PLUGIN_PREFER_HTTPS=1` → `/plugin` installs inside a session and `plugin update` do not retry over HTTPS

```sh
claude plugin marketplace add hwanyu365/agentic-dev-kit
claude plugin install adk@agentic-dev-kit
```

- The plugin name is `adk` and its commands are `/adk:*`
- Update: `claude plugin marketplace update agentic-dev-kit` → `claude plugin update adk@agentic-dev-kit` (auto-update is off by default)
  - Updating only the plugin leaves the scaffold (hooks, CI, CLAUDE.md) in already-adopted repositories unchanged → align it with `/adk:init --update` in that repository
- Plugin hooks: on session start, inject the main clone's `.adk/handoff.md` into context; right after compaction, remind the session to judge whether to move to a new one (not during a `/adk:auto` run); restrict the Bash of the two agents below to query commands; check the return format of `adk:reviewer`; block a session that handed its work to a new one from archiving itself until the handover has been cross-checked and no uncommitted or ignored files would be lost; on context compaction, keep progress state (issues, review items, owner decisions, how the issue is being run and its slow check count) in the summary and re-query the backlog instead of summarizing it; when the owner types `/adk:auto 시작` or `/adk:auto 종료`, create or remove the main clone's `.adk/auto-owner` (the session cannot type for the owner, and the template denies the session writing that file); during a `/adk:auto` run in a `dontAsk` or `auto` session, block the turn from ending so the run continues (not while the only background tasks are `gh pr checks <n> --watch`, `gh run watch <n>`, subagents or workflows; other background tasks still block), and tell the session to warn the owner first when the owner types in another mode
- Plugin agents: `adk:reviewer` (local review), `adk:spec-verifier` (spec cross-check)
  - They have no editing tools (Edit, Write), and their Bash is restricted to an allowlist by a hook: only git/gh queries and read tools pass. They do not run tests or the verification command → the caller passes the `verify.sh --check` result, and the session leaves the worktree unchanged while they run
  - Decisions are made on the words the shell actually passes (with quotes and backslashes resolved). Commands outside the list, expansions (`$`, braces, globs), substitutions, parentheses, file redirection and shell wrapping are all blocked
  - File-writing and command-execution options of allowed commands are blocked by name prefix (git `--out*`, `--ext*`, `--op*`, `--upl*`, `--exec*`, `git grep -O`, `gh api` write flags, URLs and `--hostname`, gh `--web`, gh URL arguments, `-R`/`--repo` only as OWNER/REPO regardless of position (`R` inside a short-option bundle is blocked), `repo view` arguments only allowed characters with a single `/`, `git fetch` only a remote name and refs without `:` or `+`). This list covers what was checked against each command's option docs → re-check when adding allowed commands or when a tool adds options
  - Shell builtins that re-expand arguments (`printf -v`, `test -v`) are not on the list
  - Remaining local writes: `git fetch`'s FETCH_HEAD, remote-tracking refs and objects (with the default refspec; in repositories where `remote.*.fetch` targets local branches, local refs change too), and the index refresh by `git status` and `git describe --dirty`
  - Commands run by the git config of a repository moved into with `cd` or `git -C` (`core.fsmonitor`, external diff, etc.) are also outside the hook's scope → for the same reason the agent instructions are the reference
- Claude Code v2.1.295 or later: the template's blocking hooks use `onFailure: "block"` so hook failures and timeouts also block. Older versions don't know this field, so failures end up passing

## Workflow

```mermaid
flowchart LR
  I[Request or GitHub Issue] --> S["/adk:spec"] --> T["/adk:tdd"] --> V["/adk:verify"] --> P["/adk:ship"]
  S -->|chore| V
  S <-->|"2+ decisions, screen or behavior change"| D["/adk:decide"]
  P -->|autonomy pr| R["ready → report → /adk:watch: address teammate review → approval → merge"]
  P -->|autonomy merge| M[ready → squash merge]
  R & M --> L["/adk:release"]
  A["/adk:auto"] -.->|"loops: backlog → review → new issues, until nothing is left"| S
```

| Command | What it does |
| --- | --- |
| `/adk:init` | Copies the scaffold into the current repository and fills placeholders (stack, verification command, maturity, autonomy scope, review mode, up-to-date branch requirement, situations to always check, development branch, merge method, etc.) through an interview. `--update` reads the current values of an adopted repository and compares/merges each file with the latest template |
| `/adk:spec [issue]` | Creates worktree and branch, verifies the baseline (skipped when CI passed on the starting commit) → updates `docs/spec_{function}.md`, assigns requirement IDs and TCs, zero `[확인필요]` (needs confirmation) markers. A choice that changes an existing decision (design decision, handoff, issue) is marked and asked even with `merge`. For a bug, a cause stays a hypothesis until the code that produces the symptom has been read. Reports how the issue will be run when `/adk:tdd` needs it. Creates an issue after confirmation if none exists |
| `/adk:decide` | Builds a decision page: per feature, a problem line → current and proposed side by side → what changes → choices with the recommended option preselected (a choice that changes an existing decision is marked and left unselected), and a summary at the bottom collected from the choices. Publishes as a private Artifact (local HTML file when unavailable), republishes to the same URL on feedback, and takes the owner's pasted [Copy decisions] result → records decisions in the handoff and confirms how to split them into issues (when called from `/adk:spec`, writes them into that spec instead). Used by `/adk:spec` when two or more decisions change screens or behavior |
| `/adk:tdd` | Picks how to run the issue before coding when it needs more than one slow check or has separable work (longest part and how to shorten it, what runs in parallel, expected number of slow builds/runs; re-planned when exceeded) → tests first from TCs (Red) → minimal implementation (Green) → refactor. Stops after 3 failed attempts at the same TC. Asks again when it finds a difference from an existing decision that was not in the decision report. For review comments, exhaustively counts every place the same input arrives and starts with tests. Refactor checks how long new tests take |
| `/adk:verify` | Verification command + per-spec-item cross-check of implementation location, TC and Then assertions, plus diff → spec reverse check and the result for each situation to always check (by a subagent without conversation history from `beta`, by the session for changed items at `alpha`) + security boundary mutation table + comparison of blocking mechanisms with the previous version + change scope check. On a verification time warning, finds the cause per test file. Reports elapsed time, slow check count and what to cut next for the PR body. Cross-checks are skipped for chores |
| `/adk:ship` | Commit (local review before push when review is `local`) → draft PR (PRs that depend on another open PR are stacked with `gh stack`; stacks merge with `gh stack merge`) → investigate and address CI and reviews → file follow-up issues → turn repeated comments (and the owner's standing rules that a machine can check) into rule-making issues → stop decision (up to 2 re-review rounds for B and S; mergeable when only Nits remain) → fill the PR body's run record (elapsed time, slow check count, what to cut next) → ready → with autonomy `pr`, confirm review requests and report; with `merge`, merge with the repository's merge method |
| `/adk:watch <PR>` | Watches a ready PR under autonomy `pr` (stacked PRs merge with `gh stack merge`; when new comments arrive after the whole stack is approved, reports the two options: restack and re-approve, or merge first and handle the rest in one follow-up PR); on start, first handles reviews and comments posted since the last review response comment → investigates and addresses teammate reviews (amend, push) → replies to and resolves threads → requests re-review → merge with the repository's merge method after approval of the current head. Stops and reports on comments that call for PRD or spec changes |
| `/adk:deps [PR]` | Checks Dependabot PR eligibility (author, signature, patch/minor; if off, `@dependabot recreate` or `rebase`) → CI → local subagent review → summary comment → with autonomy `merge`, squash merge when Blocking and Should Fix are 0; with `pr`, report. Majors are reported after review |
| `/adk:auto` | Fully automated run, started only by the owner. On start, gets the allow rules the run needs approved once, opens an `auto-run` record issue and asks the owner to switch to the `dontAsk` (CLI) or `auto` (also the desktop app) permission mode; in `auto` a classifier, not the allow list alone, decides calls outside the rules. Then repeats without asking: Dependabot PRs and open issues oldest first (re-queried every time; issues the owner set aside are labeled `deferred` and skipped) → when the backlog is empty, reviews for new features, improvements and defects (the target platform's manuals, API docs and release notes; running the target software to exercise the built features, including at least one new-user flow from a clean state; the repository itself) and files them as `auto` issues → each issue goes `/adk:spec` → `/adk:ship` (last step per autonomy scope); long builds and runs go to a subagent while other work remains, and the run record is copied to the record issue. Decisions not in the spec take the recommended option and are recorded; costs, cloud console, IAM, Secrets, production environment or data, autonomy scope or maturity changes, changes to an existing decision, specs or plans that conflict with the principles, PRs the owner must merge, permission denials, 3 failed attempts on one TC and Blocking or Should Fix left after the review rounds are labeled `needs-owner` and skipped. Stops when a review that recorded what it checked per axis finds nothing to do (a self-reported `end=no-items` is refused while open issues without those labels remain), or on `/adk:auto 종료`, releases once if anything merged, removes the rules it added and records the reason as `end=` in `.adk/auto` (deleting the file does not end the run) |
| `/adk:release <version>` | Checks TCs without automated tests → tag → checks the release workflow → post-release checklist |
| `/adk:handoff` | Records current state in the main clone's `.adk/handoff.md`. Also decides, when a unit of work ends, after compaction or on an unrelated request, whether to keep going or move to a new session (it keeps going when the next task depends on the conversation). It saves the handoff, asks once, starts the new session (titled with a handoff count) at the same repository or worktree root, waits for it to cross-check the handover against the repository and the owner's messages and send its first task, detaches it and archives the current one. Where no tool can start or archive sessions it only says what to do next; during `/adk:auto` it does not move |

## What gets added to a project

| Path | Role |
| --- | --- |
| `CLAUDE.md` | Source of rules: principles, procedures, verification command, maturity, autonomy scope, GIT, docs and comments |
| `docs/specification.md` | Index + common constraints |
| `docs/spec_{function}.md` | Per-feature spec (§1–§7) |
| `docs/rules_spec.md` | Spec writing rules |
| `.claude/settings.json` | Permissions needed for autonomy `pr`, deny Read of secret files, deny commands that skip pre-commit, deny the session writing the `/adk:auto` start proof `.adk/auto-owner`, set the git hook path on session start (the session continues even if it fails), check the hook path right before commit commands, and the commit/merge gate hook right before every Bash command. PreToolUse hooks block even when they fail. Not applied to sessions opened outside the repository root. allow applies only to paths where workspace trust was accepted |
| `.githooks/pre-commit` | Checks the working tree git is committing for secret files and post-verification changes, and blocks the commit otherwise. The hook path is set by `hooks-path.sh` |
| `.claude/hooks/hooks-path.sh` | Sets the git hook path to `.githooks`. Fails without changing anything if an existing `.git/hooks` is present or a different path is set. Called by the session start hook and `verify.sh`; `--check` is called by the hook right before commit commands |
| `.claude/hooks/commit-gate.sh` | Right before every Bash command, parses the options of `git … commit` and blocks, regardless of value: forms that disable pre-commit (`-n` inside a short-option bundle, abbreviations of `--no-verify`); commands that change `core.hooksPath`, `help.autocorrect`, `alias.*`, `include.*` or `includeIf.*` via `-c`, `--config-env` or `git config`; `GIT_CONFIG*` environment variables; and commits with `--git-dir`, `--work-tree`, `GIT_DIR`, `GIT_WORK_TREE` or `GIT_COMMON_DIR` (case-insensitive; `git config` reads and unsets are blocked too). Unknown git global options are blocked if followed by `commit`, `config`, `-c` or `--config-env`; after stripping wrapping commands (`env`, `time`, `exec`, `sudo`, `xargs`, etc.), a non-git command is blocked if `git` appears among the remaining words; `env -S` and `--split-string` are blocked regardless of content. Value positions and paths after `--` are not treated as options. `(`, `{`, `}`, `!` outside the command position and `<(…)`, `>(…)` do not split commands; the body of a function definition `f() { …; }` is read as commands; a `(` outside the command position (arrays, extglob) is not parsed, so the command is blocked if it contains `commit`; words determined at run time (variables, substitutions, globs, braces) are blocked anywhere before `--` when unquoted, and in option positions when quoted. Expansions in the command name position are blocked if followed by `commit` or `config`; expansions in git global option or subcommand positions are blocked when unquoted, and when quoted the following words are judged as commit arguments; expansions in the arguments of `-c` or `git config` are blocked too |
| `.claude/hooks/merge-gate.sh` | Right before `gh pr merge` or `gh stack merge`, checks CI passed, a review summary for the current head (author verified) and 0 Blocking items (plus `--match-head-commit` for `gh pr merge`), and blocks otherwise. For Dependabot PRs it also accepts a summary from the session account, but checks that every commit is authored by Dependabot and signed by GitHub (`web-flow`) and is patch/minor. Only allowlisted flags are accepted and the flag of the merge method chosen in `CLAUDE.md` (`squash`, `rebase` or `merge`; `squash` when the line is absent) is required (`--admin`, `--auto`, etc. are blocked); unquoted expansions in arguments and merges after `export`ing expanded words are also blocked. For gh, if the text merge appears it must be an allowed subcommand; other commands (except allowed commands such as `git` and `echo`) are blocked if the word `merge` or `gh…merge` appears. For `gh stack merge`, only `gh stack merge <PR or stack number> --<merge method>` (also `--merge-method <merge method>`, `-y`, `--yes`) is accepted; the gate resolves the PRs to be merged (from the bottom of the stack up to that PR, or the whole stack) and checks each one. It cannot pin the checked head or set the commit message for stacks |
| `.claude/hooks/segments.awk`, `hook-lib.sh` | Command parsing used by the commit and merge gates. Treats quoted, heredoc and here-string bodies as data, removes redirection fd numbers and target words from arguments, reads the inside of `$(...)`, `` `...` `` and subshells as commands, and strips shell reserved words and wrappers like env and timeout. For commands the gates do not judge, the parser (awk) is the only external process started |
| `.claude/hooks/verify.sh` | Traceability check + verification command. Records the working tree that passed, and blocks at commit time (pre-commit) if it has changed. Skips the verification command when the tree is the same as the last full pass or every file changed since then is within `.github/verify-skip-paths` (CI always runs it in full on pull requests). `--full` always runs it. Fails if the git hook path is not set correctly |
| `.github/workflows/ci.yml` | Secret file guard + traceability check + verification command. A development-branch push whose tree already passed CI reuses that result |
| `.github/ci-reuse.sh` | Decides whether a push or tag can reuse a passed check: same tree as the commit itself or the head of the PR that merged it, and every GitHub Actions check run of that name succeeded. Runs the verification when it cannot decide |
| `.claude/guides/`, `.claude/hooks/guide.sh` | Rules needed only for one kind of command (commit, PR, merge). The hook puts the document into context the first time the session runs that command, and again after compaction. It never blocks the command. Keeps `CLAUDE.md` under a size cap |
| `.claude/hooks/verify-time.sh` | Warns when the full verification run took more than 1.5× and at least 30 s longer than the previous one (recorded in the common git directory by `verify.sh`) |
| `.github/spec-trace.sh` | Cross-checks spec ↔ TC ↔ test names (the string `TC#n`, the identifier `tc{n}` on definition lines; missing items, orphan TCs, `[확인필요]`, format violations, test deletion warnings). Report-only at maturity `poc` |
| `.github/verify-skip-paths` | Paths the verification command does not read (one git pathspec per line, empty by default). Read by `verify.sh` only |
| `.github/secret-files.regex` | List of files that must not be committed. Read by both the CI guard and `.githooks/pre-commit` |
| `.github/workflows/claude.yml` | `@claude` in issues and PRs (owners and collaborators only; review and Q&A only, commits and pushes blocked). Only when review is `github` |
| `.github/workflows/claude-review.yml` | Automatic PR review (same-repository branches only, fixed format). Only when review is `github`. When `local`, `/adk:ship` reviews with a local subagent |
| Common to both workflows | Reduces paths by which prompt injection in comments or PR bodies could read and post runner secrets: blocks file tool reads outside the repository (`blockReadsOutsideWorkingDirectories`), removes credentials from subprocess environments (`CLAUDE_CODE_SUBPROCESS_ENV_SCRUB`), and sets the permission mode explicitly (review `default`, `@claude` `acceptEdits`) to deny tool calls outside the allowlist → the action's default auto mode would pass those calls to a safety review. Remaining paths: the GitHub App token (used by `gh` and also embedded in the origin URL in `.git/config`), and subprocesses reading the parent process's `/proc/<pid>/environ` (no PID isolation) |
| `.github/workflows/release.yml` | `v*` tag → verification (skipped when the tagged commit passed CI) → artifacts → GitHub Release |
| `.github/ISSUE_TEMPLATE/`, `pull_request_template.md` | Stories and acceptance criteria, reproduction steps, chore, PR verification items |

### Autonomy scope

| Value | What the agent does without asking |
| --- | --- |
| `pr` (default) | Repositories with teammate review. Addresses reviews and CI up to ready. Responding to teammate reviews and merging happen after running `/adk:watch` |
| `merge` | Repositories without teammate review. Up to addressing reviews and squash merge |

With `merge`, only decisions not in the spec that are hard to undo or change product direction are asked; the rest take the recommended option and are reported. Either way, costs, cloud and Secrets, production data, and changes to autonomy scope or maturity are asked first. During a `/adk:auto` run nothing is asked: decisions take the recommended option and are recorded, and the other cases are skipped as `needs-owner` issues.

## Repository structure

```
.claude-plugin/marketplace.json   # marketplace → plugins/adk
plugins/adk/
  .claude-plugin/plugin.json
  skills/<command>/SKILL.md
  agents/                         # read-only review and spec cross-check agents
  hooks/                          # handoff injection, move reminder after compaction, blocking remote writes by read-only agents, review format check, items kept on compaction, /adk:auto start proof and continuing a run
  template/                       # project scaffold copied by /adk:init
docs/benchmark.md
```
