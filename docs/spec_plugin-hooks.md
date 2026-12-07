# agentic-dev-kit — 플러그인 차단 hook 의 실패 처리

## 1. 개요

- 문서 정보: 작성 2026-12-07 / 기준 커밋 `a4cf71a` (origin/main) / 이슈 GH#111
- 기능: 플러그인 `hooks/hooks.json` 의 PreToolUse 차단 hook 이 실패하면 도구 호출을 막는다
- 목적 (Why)
  - `onFailure` 가 없는 hook 은 실패·시간 초과해도 동작이 진행된다 [as-built: https://code.claude.com/docs/en/hooks "Block the action when a hook fails"]
  - 읽기 전용 agent 의 Bash 제한(`readonly-agent.sh`)이 실패하면 제한 없이 Bash 가 실행된다 → 템플릿 차단 hook 은 이미 `onFailure: block` 이다 (커밋 게이트 스펙 FR#4)

## 2. 목표 및 범위

- In Scope: 플러그인 `hooks/hooks.json` 의 PreToolUse hook
- Out of Scope
  - Stop·SubagentStop hook → `onFailure` 가 적용되지 않는 이벤트다 [as-built: 같은 문서 "No effect on Stop, SubagentStop, TaskCompleted, TeammateIdle"]
  - SessionStart·PreCompact·UserPromptSubmit hook → 막는 장치가 아니다

## 3. 요구사항

- `FR#1` [요구사항] 플러그인 `hooks/hooks.json` 의 PreToolUse hook 은 모두 `"onFailure": "block"` 이다.

  ```
  Given 읽기 전용 agent 의 Bash 제한 hook 이 시작에 실패하거나 시간 초과한다
  When  그 agent 가 Bash 를 호출한다
  Then  호출이 실행되지 않는다
  ```

  - 플러그인 hook 에 적용되는지는 문서가 "settings.json 의 hooks 와 같은 형태" 로만 적는다 [as-built: https://code.claude.com/docs/en/plugins/components.md "Hooks"] → `claude plugin validate` 가 받는지로 형태를 확인한다

## 6. 동작 로직 및 정책

| D | 결정 | 기각한 대안 | 근거 |
| --- | --- | --- | --- |
| D1 | PreToolUse hook 전부에 `block` [FR#1] (자동 실행 권장안 2026-12-07) | 제한 hook 만 지정 | 플러그인 PreToolUse hook 은 지금 제한 hook 뿐이고, 새 PreToolUse hook 도 도구 호출을 거르는 장치다 → 허용 목록 원칙대로 실패를 통과로 두지 않는다 |

## 7. 테스트 및 검증 기준

| TC | 대상 | Then | 비고 |
| --- | --- | --- | --- |
| TC#135 | FR#1 | `hooks.json` 의 PreToolUse hook 마다 `onFailure` 가 `block`, PreToolUse hook 이 하나 이상 있음 | `tests/readonly-agent.test.sh` |

## 부록 — 변경 이력

- GH-111: 플러그인 PreToolUse hook 에 `onFailure: block`
