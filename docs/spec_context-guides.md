# agentic-dev-kit — CLAUDE.md 크기 상한과 작업별 규칙 문서

## 1. 개요

- 문서 정보: 작성 2027-01-02 / 기준 커밋 `cf9fb55` (origin/main) / 이슈 GH#151
- 기능: 늘 필요한 규칙만 `CLAUDE.md` 에 두고, 작업별 상세 규칙은 그 작업의 명령을 쓸 때 hook 이 컨텍스트에 넣는다
- 목적 (Why)
  - 지침이 길어지면 긴 세션에서 중간 규칙을 놓친다.
  - 게이트의 해석 규칙처럼 막혔을 때만 필요한 설명이 늘 읽는 자리에 있다.

## 2. 목표 및 범위

- In Scope: 템플릿 `CLAUDE.md`·`.claude/guides/`·`.claude/hooks/guide.sh`·`.claude/settings.json`, adk 자신의 같은 파일, `/adk:init --update`, README, `docs/benchmark.md`
- Out of Scope
  - 스킬 본문 크기 → `tests/skill-size.test.sh` 가 이미 상한을 둔다.
  - CI 리뷰와 `adk:reviewer` 의 기준 → 원칙은 `CLAUDE.md` 에 남고, 옮긴 문서를 읽을 일이 없다.

## 3. 요구사항

### 3.1 사용자 스토리

- `US#1` [요구사항] 긴 세션으로 개발하는 저장소 소유자로서, 중간 규칙을 놓치지 않도록, 늘 필요한 규칙만 `CLAUDE.md` 에 있고 나머지는 필요한 순간에 들어오기를 원한다. → FR#1~FR#6

### 3.2 기능 요구사항

- `FR#1` [요구사항] 크기 상한

  ```
  Given 템플릿을 렌더한 CLAUDE.md
  When  크기를 검사한다
  Then  상한(D1)을 넘으면 테스트가 실패한다
  ```

- `FR#2` [요구사항] 주입

  ```
  Given 작업별 규칙 문서와 그 문서를 부르는 명령이 settings.json 에 등록돼 있다
  When  세션이 그 명령을 처음 쓴다
  Then  PreToolUse hook 이 문서 내용을 컨텍스트에 넣는다
  And   같은 세션에서는 다시 넣지 않는다
  And   서브에이전트의 사용은 main 세션의 기록과 따로 센다
  ```

- `FR#3` [요구사항] 압축 뒤에는 다시 넣는다

  ```
  Given 문서를 넣은 뒤 압축이 일어났다
  When  그 명령을 다시 쓴다
  Then  문서를 다시 넣는다
  ```

- `FR#4` [요구사항] 실패 경로

  ```
  Given 문서 파일이 없거나 hook 입력을 읽지 못한다
  When  hook 이 돈다
  Then  명령을 막지 않고, 문서를 넣지 못한 것을 컨텍스트에 알린다
  ```

- `FR#5` [요구사항] 옮긴 규칙은 지우지 않는다

  ```
  Given CLAUDE.md 에서 문서로 옮긴 규칙
  Then  CLAUDE.md 에는 문서를 읽을 시점과 경로가 남는다
  And   커밋·merge 게이트의 거부 메시지는 문서 경로를 가리킨다
  And   `/adk:init --update` 는 옮겨진 절에서 저장소가 고치거나 더한 줄을 문서로 옮길지 묻는다
  ```

- `FR#6` [요구사항] 해당 없는 명령에는 넣지 않는다

  ```
  Given Claude Code 가 명령을 하위 명령으로 나누지 못해 if 조건 없이 hook 을 부른다
  When  hook 입력에 그 문서를 부르는 작업의 글자가 없다
  Then  문서를 넣지 않고 넣었다는 표시도 남기지 않는다
  ```

### 3.3 비기능 요구사항

- `NFR#1` [요구사항] 상태 파일은 작업 트리 밖에 둔다 → 검증 통과 기록이 무효가 되지 않는다.

## 6. 동작 로직 및 정책

### 6.1 문서와 등록 [FR#2]

| 문서 (`.claude/guides/`) | 내용 | 부르는 명령 |
| --- | --- | --- |
| `commit.md` | pre-commit·커밋 게이트의 해석 규칙과 막지 못하는 범위 | `git commit`, `git … commit` |
| `pr.md` | 스택 PR 규칙 | `gh pr create`, `gh stack merge` |
| `merge.md` | merge 게이트의 해석 규칙과 막지 못하는 범위 | `gh pr merge`, `gh stack merge` |

- 등록은 `settings.json` 의 `if` 조건이다 → 문서와 명령의 짝이 한 곳에 있고, 해당 없는 단순 명령에서는 hook 프로세스가 뜨지 않는다.
- Claude Code 는 명령을 하위 명령으로 나누지 못하면 `if` 를 적용하지 않고 hook 을 부른다 [as-built: https://code.claude.com/docs/en/hooks "it runs your hook without applying the pattern"] → `guide.sh` 가 글자를 한 번 더 확인한다 [FR#6]. 입력 전체를 보므로 설명·경로에 그 글자가 있으면 더 넣을 수 있다.
- 상태: `${TMPDIR:-/tmp}/adk-guide/<session_id>/<agent_id 또는 main>-<문서>`
- 압축 뒤 SessionStart(`compact`)가 그 세션의 상태를 지운다 [FR#3].

### 6.n 설계 결정

| 결정 | 선택 | 기각한 대안 | 근거 |
| --- | --- | --- | --- |
| D1 | 렌더한 템플릿 `CLAUDE.md` 상한 26,000바이트 (agent 기본값) | 상한 없음, 토큰 수 측정 | 옮긴 뒤 크기에 뒤 이슈의 추가분 여유를 더한 값. 토큰 수는 로컬에서 정확히 잴 수 없다 |
| D2 | hook 은 템플릿 `.claude/hooks/` | 플러그인 hook | 플러그인 PreToolUse hook 은 `onFailure: block` 이어야 한다 (`spec_plugin-hooks.md` D1) → 주입 실패가 명령을 막지 않아야 하는 FR#4 와 어긋난다 |
| D3 | `additionalContext` 로 넣고 명령은 통과 | 첫 명령을 거부하고 문서를 사유로 줌 | 막지 않고, 커밋 형식처럼 명령 전에 필요한 것은 `CLAUDE.md` 에 남긴다 |
| D4 | 문서는 `.claude/guides/` | `.claude/rules/`, `docs/` | `.claude/rules/` 는 시작할 때 읽혀 크기가 줄지 않고, `docs/` 는 프로젝트 문서 자리다 |

- 막지 못하는 범위
  - `if` 조건에 맞지 않는 형태(`sh -c "git commit"` 등)는 문서를 넣지 않는다.
  - 문서는 명령 결과와 함께 들어온다 [as-built: https://code.claude.com/docs/en/hooks "String added to Claude's context alongside the tool result"] → 첫 명령은 문서 없이 실행된다.

## 7. 테스트 및 검증 기준

| TC | 시나리오 | 대상 | 비고 |
| --- | --- | --- | --- |
| `TC#175` | 렌더한 템플릿 `CLAUDE.md` 가 상한 안이고, 넘는 파일은 실패 | [US#1, FR#1, D1] | `tests/claude-size.test.sh` |
| `TC#176` | 첫 호출은 문서를 넣고 두 번째는 무출력, 다른 문서·다른 세션·서브에이전트는 따로 | [FR#2, NFR#1] | `tests/guide.test.sh` |
| `TC#177` | compact 초기화 뒤 다시 넣음, 다른 세션의 상태는 남음 | [FR#3] | `tests/guide.test.sh` |
| `TC#178` | 문서 없음·입력 해석 실패는 종료 코드 0 과 알림 | [FR#4] | `tests/guide.test.sh` |
| `TC#179` | 등록된 `if` 명령과 문서의 짝, 문서마다 파일 존재, `CLAUDE.md` 에 문서 경로, 커밋·merge 게이트 거부 메시지에 경로, 옮긴 규칙이 문서에 있음, adk 자신의 사본 등록 | [FR#2, FR#5, D2, D4] | `tests/guide.test.sh` |
| `TC#182` | if 조건 없이 불린 해당 없는 명령은 무출력, 그 뒤의 해당 명령에는 넣음 | [FR#6] | `tests/guide.test.sh` |
| `TC#180` | Claude Code 에서 첫 `git commit` 에 문서가 컨텍스트에 들어온다 | [FR#2, D3] | (수동) 실제 세션에서 |

## 부록. 변경 이력

- GH-151: `CLAUDE.md` 크기 상한과 작업별 규칙 주입
- GH-151: 하위 명령으로 나누지 못하는 명령에서 해당 없는 문서를 넣지 않음
