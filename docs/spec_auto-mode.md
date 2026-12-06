# agentic-dev-kit — 완전 자동화 실행 (`/adk:auto`)

## 1. 개요

- 문서 정보: 작성 2026-12-06 / 기준 커밋 `d723b93` (origin/main) / 이슈 GH#96·GH#99·GH#100
- 기능: 저장소 소유자의 시작 지시 한 번으로 agent 가 백로그를 스펙 → TDD → 검증 → PR → (merge) → 배포까지 승인 없이 반복한다
- 목적 (Why)
  - 자율 범위 `merge` 는 한 이슈를 지시받아 처리하는 단위다 → 이슈가 끝나면 다음 일을 스스로 고르지 않는다.
  - 진행 중 권한 승인 프롬프트·결정 질문에서 멈춘다 → 소유자가 자리를 비우면 그대로 대기한다.

## 2. 목표 및 범위

- In Scope: 스킬 `plugins/adk/skills/auto/` (`SKILL.md`, 주기 절차 `cycle.md`), 플러그인 Stop hook `plugins/adk/hooks/auto-continue.sh` 와 `hooks.json` 등록, 템플릿·adk `CLAUDE.md` 의 절차 도구 줄과 자율 범위 절, README 명령 표·흐름도·hook 설명, `docs/benchmark.md`, adk `CLAUDE.md` 검증 명령·`test.yml`
- Out of Scope
  - 권한 모드 전환 → agent·스킬은 세션 권한 모드를 바꿀 수 없다. 소유자가 바꾼다 (D3)
  - 세션 밖에서 이어 가기(클라우드 예약 작업, GitHub Actions 로 재시작) → 한 세션 안에서만 이어 간다 (D5)
  - 비용·IAM·Secrets·운영 데이터·자율 범위·성숙도 변경의 사전 승인 → 실행 중에는 하지 않고 이슈로 남긴다 (D4)

## 3. 요구사항

### 3.1 사용자 스토리

- `US#1` 저장소 소유자로서, 자리를 비운 동안에도 agent 가 백로그를 스스로 처리하게 하기 위해, 시작 지시 한 번으로 승인 없이 끝까지 도는 완전 자동화 실행을 원한다 [요구사항] → FR#1~FR#8

### 3.2 기능 요구사항

- `FR#1` [요구사항] 시작 (소유자 결정 2026-12-06: D1·D2·D3)

  ```
  Given ADK 저장소 main 클론의 최상위에서 연 세션이고 자율 범위가 pr 또는 merge 다 → .adk/auto·settings.local.json 은 main 클론의 것이다
  When  소유자가 /adk:auto 시작 을 지시한다
  Then  검토 입력(source: 대상 플랫폼·도메인의 매뉴얼·API·업데이트 기록, run: 대상 SW 실행 방법)을 CLAUDE.md·README·지난 실행 기록에서 찾고 없으면 소유자에게 묻는다
  And   실행에 필요한 허용 규칙(워크트리 상위 폴더의 additionalDirectories 포함) 목록을 보여 승인받고, 승인한 것만 main 클론 .claude/settings.local.json 에 더한다
  And   auto-run·auto·needs-owner 라벨이 없으면 만들고, auto-run 라벨의 실행 기록 이슈를 만든다
  And   main 클론 .adk/auto 에 처리 수 0·기록 이슈 번호·시작 시각·검토 입력·더한 규칙을 적는다
  And   권한 모드를 dontAsk(CLI) 또는 auto(데스크톱 앱 포함)로 두라고 안내한다
  When  세션이 main 클론 최상위가 아니거나 ADK 저장소가 아니다
  Then  시작하지 않고 알린다
  When  .adk/auto 가 이미 있다
  Then  새로 시작하지 않고 진행 상태를 보여 준다
  When  agent 가 스스로 /adk:auto 를 부르려 한다
  Then  부를 수 없다 → 시작은 소유자 지시만이다
  ```

- `FR#2` [요구사항] 멈추지 않고 이어 가기 (소유자 결정 2026-12-06: D5·D12)

  ```
  Given ADK 저장소이고 main 클론에 .adk/auto 가 있다
  When  권한 모드가 dontAsk 또는 auto 인 세션에서 agent 가 턴을 끝내려 하고, 실행 중인 백그라운드 작업이 없다
  Then  Stop hook 이 종료를 막고 처리 수와 주기 절차 파일 경로를 담은 이유를 돌려준다
  When  권한 모드가 dontAsk·auto 가 아니다 (default·acceptEdits·plan·bypassPermissions)
  Then  종료를 막지 않고 dontAsk 또는 auto 로 바꾸라는 안내만 보인다
  When  .adk/auto 가 없거나, ADK 저장소가 아니거나, 백그라운드 작업이 실행 중이거나, hook 입력을 읽지 못한다
  Then  종료를 막지 않는다
  ```

- `FR#3` [요구사항] 백로그 순서와 검토 (소유자 결정 2026-12-06: D6)

  ```
  Given 실행 중이다
  When  다음 작업을 고른다
  Then  진행 중인 이슈(브랜치·워크트리·PR 이 있음)를 먼저 잇고, 그다음 열린 Dependabot PR(/adk:deps) → needs-owner·auto-run 라벨이 없는 열린 이슈 중 오래된 것 순서로 고른다
  When  고를 것이 없다
  Then  검토한다: 외부 자료(source)와 지금 기능의 대조, 대상 SW 를 run 대로 실행해 기능을 구동한 관측, 저장소 안 확인(스펙과 동작 대조, main CI 실패, 스펙의 미확인 항목 태그, handoff 보류 후보, 지난 리뷰 Nits)으로 신규 기능·개선점·결함을 찾는다
  And   결함은 실행·테스트로 재현한 것만 결함으로 등록한다
  And   찾은 항목을 auto 라벨 이슈로 등록하고 바로 그 이슈로 진행한다
  And   열린 이슈(needs-owner 포함)·최근 닫힌 이슈와 같은 항목은 새로 등록하지 않는다 → 건너뛴 항목·소유자가 닫은 항목이 다시 올라오지 않는다
  And   source·run 이 비어 있으면 그 검토는 건너뛰고 실행 기록에 적는다
  When  검토 후 등록할 항목이 없다
  Then  종료한다 (FR#7)
  ```

- `FR#4` [요구사항] 주기 (소유자 결정 2026-12-06: D2)

  ```
  Given 고른 이슈
  Then  /adk:spec → /adk:tdd → /adk:verify → /adk:ship 을 거치고, ship 의 마지막 단계는 자율 범위 값대로다 (merge: squash merge, pr: ready 후 실행 기록에 남기고 다음 이슈)
  And   CI·리뷰 대기는 백그라운드 명령으로 기다린다
  And   이슈 하나가 끝나면 처리 수를 1 올리고 실행 기록 이슈에 결과·PR·고른 권장안·건너뛴 것을 코멘트하고 handoff 를 갱신한다 → 압축·세션 교체 뒤에도 이어 간다
  ```

- `FR#5` [요구사항] 결정 질문 대신 권장안 (소유자 결정 2026-12-06: D4)

  ```
  Given 실행 중 스펙에 없는 결정이 필요하다
  Then  묻지 않고 권장안을 고른다
  And   그 결정을 스펙 설계 결정 표·PR 본문·실행 기록 코멘트·handoff 에 "자동 실행 권장안" 으로 남긴다
  ```

- `FR#6` [요구사항] 건너뛰기 (소유자 결정 2026-12-06: D3·D4, GH#99: D13)

  ```
  Given 실행 중이다
  When  비용·클라우드 콘솔·IAM·Secrets·운영 환경·실사용 데이터·자율 범위·성숙도 변경이 필요하거나, 스펙·계획이 CLAUDE.md 원칙과 충돌하거나, CLAUDE.md 가 소유자 merge 로 정한 PR 이거나, 도구 호출이 권한(dontAsk 의 허용 규칙 밖, auto 의 분류기 거부)으로 거부되거나, 같은 TC 수정이 3번 실패하거나, 리뷰 멈춤 기준(재리뷰 2라운드)을 넘어 Blocking·Should Fix 가 남는다
  Then  그 이슈에 needs-owner 라벨과 사유 코멘트를 남기고, 처리 수에 세고, 다음 작업으로 간다 (대기하지 않는다)
  And   만들던 브랜치·워크트리·draft PR 은 남겨 두고 위치를 코멘트에 적는다
  ```

- `FR#7` [요구사항] 종료 (소유자 결정 2026-12-06: D6·D9)

  ```
  When  검토 후 진행할 항목이 없거나(FR#3), 소유자가 /adk:auto 종료 를 지시한다
  Then  진행 중인 단계는 커밋·push 된 지점까지만 정리하고 새 단계를 시작하지 않는다
  And   실행 기록 이슈에 요약(처리·건너뜀·고른 권장안·남은 브랜치)을 코멘트하고 닫는다
  And   handoff 를 갱신하고, .adk/auto 에 적힌 규칙만 settings.local.json 에서 지우고, .adk/auto 를 지운다
  When  settings.local.json 쓰기가 권한으로 거부된다 (.claude 보호 경로)
  Then  지울 규칙을 보고에 적고 .adk/auto 는 지운다
  And   권한 모드를 원래대로 돌리라고 안내한다
  ```

- `FR#8` [요구사항] 배포 (소유자 결정 2026-12-06: D7)

  ```
  Given 종료 단계이고 이번 실행에서 main 에 merge 된 변경이 있다
  Then  CLAUDE.md 에 배포 절이 있으면 그 절대로, 없으면 /adk:release 절차대로 한 번 배포한다. 노트 확인은 받지 않고 노트를 실행 기록에 남긴다
  When  /adk:release 1-1 의 확인하지 않은 수동 TC 가 남거나, 배포가 운영 환경 변경이다
  Then  배포하지 않고 사유를 실행 기록과 needs-owner 이슈로 남긴다
  ```

### 3.3 비기능 요구사항

- `NFR#1` [요구사항] Stop hook 은 POSIX sh·POSIX 기본 도구(sed·grep·tr·head·dirname)와 git 만 쓰고 GNU·BSD 어느 쪽에서도 같게 동작한다 → 적용 저장소 OS 에서 추가 설치 없이 돈다.
- `NFR#2` [요구사항] 승인 대기 없이 이어 가는 모드에서만 이어 가고, 막는 장치는 바꾸지 않는다 (D12).
  - 실행은 dontAsk·auto 모드에서만 이어 간다 → 두 모드 모두 일상 호출을 묻지 않는다.
    - dontAsk: 허용 규칙 밖 호출은 거부된다.
    - auto: 허용 규칙 밖 호출은 분류기가 허용·거부한다 → 허용 목록이 유일한 경계가 아니다 (막지 못하는 범위). 분류기가 연속 3회·모두 20회 막으면 승인 프롬프트로 돌아가 소유자를 기다린다.
  - `bypassPermissions` 에서는 이어 가지 않고, deny 규칙·커밋·merge 게이트를 바꾸지 않는다 → 두 모드 모두 이 장치가 그대로 막는다.
  - 더하는 허용 규칙은 소유자가 시작 때 승인한 것뿐이고, 종료 때 그 규칙만 지운다.

## 6. 동작 로직 및 정책

| D | 결정 | 기각한 대안 | 근거 |
| --- | --- | --- | --- |
| D1 | 실행 상태(`/adk:auto` + main 클론 `.adk/auto`)로 둔다 [FR#1] (소유자 결정 2026-12-06) | 자율 범위 표의 새 값 `auto` | 자율 범위는 저장소 성격(팀원 리뷰 유무)이다. 값을 바꾸는 PR 은 "먼저 묻는 예외" 라 소유자가 직접 merge 한다 → 켜고 끌 때마다 PR 이 필요하다 |
| D2 | `pr`·`merge` 모두 허용, 이슈의 마지막 단계는 자율 범위대로 [FR#4] (소유자 결정 2026-12-06) | `merge` 저장소만 | 팀원 리뷰 규칙을 우회하지 않고 pr 저장소도 ready PR 을 쌓아 둔다 |
| D3 | 시작 때 승인한 허용 규칙 + 승인 대기 없는 권한 모드(dontAsk, 데스크톱은 auto → D12) [FR#1 FR#2 FR#6 NFR#2] (소유자 결정 2026-12-06) | `bypassPermissions` | dontAsk 는 허용 규칙 밖 호출과 결정 질문을 묻지 않고 거부한다 → "대기하지 않고 건너뜀" 이 그대로 된다. bypass 는 deny 밖 모든 호출을 허용한다. 프로젝트 설정의 `defaultMode` 는 새 세션에만 적용되고 실행 중 세션의 모드는 소유자만 바꾼다 |
| D4 | 결정은 권장안으로 진행·기록, 비용·권한·운영·자율 범위·성숙도 변경은 건너뛰고 `needs-owner` 이슈 [FR#5 FR#6] (소유자 결정 2026-12-06) | 시작 때 범주별 사전 승인 | 되돌리기 어려운 변경은 소유자가 없을 때 일어나지 않고, 일반 결정은 기록이 남아 돌아와서 뒤집을 수 있다 |
| D5 | 플러그인 Stop hook 이 dontAsk·auto 세션의 종료를 막아 같은 세션에서 이어 간다 [FR#2] (소유자 결정 2026-12-06) | `/loop` 자기 주기 반복 | 같은 컨텍스트에서 바로 이어 가고 `.adk/auto` 를 지우면 멈춘다. 백그라운드 작업이 있으면 막지 않는다 → 완료 알림이 다음 턴을 연다. 막을 조건이 계속 남아도 Claude Code 가 도구 호출 없는 연속 block 을 8회에서 끊는다 |
| D6 | 등록 이슈를 모두 처리하고, 그 뒤 검토로 찾은 항목을 등록해 진행하며, 검토 후 진행할 항목이 없으면 종료 [FR#3 FR#7] (소유자 결정 2026-12-06) | 처리 이슈 수 상한(기본 5), 시간 상한, 상한 없음 | 소유자가 등록한 일은 끝까지 하고, 멈추는 기준은 할 일이 남았는가다. 이미 열린 이슈와 같은 항목을 다시 만들지 않으므로 건너뛴 항목으로 되돌아가는 반복이 없다 (같은 항목 제외는 agent 기본값) |
| D7 | 종료 단계에 한 번 배포 [FR#8] (소유자 결정 2026-12-06) | 이슈마다, 배포 안 함 | 실행 하나가 버전 하나가 된다. 수동 TC 가 남으면 성숙도 규칙대로 막힌다 |
| D8 | 검토로 만든 이슈에 `auto` 라벨을 달고 바로 진행 [FR#3] (소유자 결정 2026-12-06) | 이슈만 만들고 종료 | 라벨로 agent 가 만든 이슈를 걸러 볼 수 있다 |
| D9 | 실행마다 `auto-run` 기록 이슈 + handoff [FR#4 FR#7] (소유자 결정 2026-12-06) | handoff 만 | handoff 는 로컬 파일이다 → 다른 기기에서 진행 상태를 볼 수 있는 자리는 이슈뿐이다 |
| D11 | 검토는 외부 자료(대상 플랫폼·도메인의 매뉴얼·API·업데이트 기록)와 대상 SW 실행 관측까지 본다. 출처·실행 방법은 시작 때 정해 `.adk/auto` 에 둔다 [FR#1 FR#3] (소유자 지시 2026-12-06, 저장 위치는 agent 기본값) | 저장소 안만 검토, 틀에 자리표시자로 고정 | 저장소 안만 보면 대상이 바뀐 것(새 API·폐기·업데이트)과 실제로 구동했을 때의 문제를 놓친다. 출처·실행 방법은 프로젝트마다 다르고 실행마다 바뀔 수 있다 |
| D10 | `/adk:auto` 는 `disable-model-invocation` [FR#1] (agent 기본값) | 모델도 부를 수 있음 | 승인 없이 도는 실행은 소유자 지시로만 시작한다 |
| D12 | Stop hook 은 dontAsk 와 auto 에서 이어 간다 [FR#2 NFR#2] (소유자 결정 2026-12-06, GH#100) | dontAsk 만 유지하고 데스크톱 사용자에게 터미널 실행 안내 | 데스크톱 앱은 dontAsk 를 고를 수 없다(공식 문서 desktop.md). auto 도 일상 호출을 묻지 않아 이어 가도 승인 대기로 멈추지 않는다. 대가는 허용 목록 밖 호출을 분류기 판단으로 실행하는 것 → 막지 못하는 범위로 문서에 적는다. bypassPermissions 는 deny 밖 모든 호출을 허용하므로 제외한다 |
| D13 | 실행 중 스펙·계획이 CLAUDE.md 원칙과 충돌하면 `needs-owner` 로 건너뛴다 [FR#6] (agent 기본값, GH#99) | 스펙에 없는 결정으로 보고 권장안 | 원칙 절은 충돌하면 소유자에게 묻게 한다 → 권장안으로 넘기면 원칙이 자동 실행 중에만 풀린다 |

## 7. 테스트 및 검증 기준

| TC | 대상 | Then | 비고 |
| --- | --- | --- | --- |
| TC#118 | FR#2 NFR#1 | Stop hook: ADK 저장소 + `.adk/auto` + `permission_mode` dontAsk 또는 auto + 백그라운드 작업 없음(키 없음·빈 배열)이면 `decision` block JSON 이고 이유에 처리 수와 주기 절차 경로가 있음. `stop_hook_active` 가 true 여도 block | `tests/auto-continue.test.sh` |
| TC#119 | FR#2 | Stop hook: `.adk/auto` 없음, ADK 저장소 아님(`## 자율 범위` 없음), 백그라운드 작업 있음(한 줄·여러 줄 JSON), 입력 읽기 실패면 출력 없이 종료 코드 0. dontAsk·auto 가 아니면(default·acceptEdits·plan·bypassPermissions·키 없음) block 없이 모드 안내만 | `tests/auto-continue.test.sh` |
| TC#120 | FR#2 | Stop hook: 세션 cwd 가 링크된 워크트리여도 main 클론의 `.adk/auto` 를 본다 | `tests/auto-continue.test.sh` |
| TC#121 | FR#1 FR#7 NFR#2 D10 | `skills/auto/SKILL.md`: `disable-model-invocation`, 시작 전 확인(최상위·ADK·이미 실행 중), 검토 입력(source·run) 정하기, 허용 규칙 승인·기록(`.adk/auto` 삭제·`.adk` 편집은 절대 경로, 플러그인 `skills` 읽기 규칙은 버전 폴더를 `*` 로, push 는 작업 브랜치 패턴, 막지 못하는 범위 표시)·종료 때 그 규칙만 제거·거부 시 보고, 라벨·기록 이슈, `.adk/auto` 항목, dontAsk·auto 안내와 auto 의 막지 못하는 범위, 종료 절차가 cycle.md 4 를 가리킴 | (수동) 대조 |
| TC#122 | FR#3 FR#4 FR#5 FR#6 FR#7 FR#8 | `skills/auto/cycle.md`: 백로그 순서와 검토(외부 자료·대상 실행·저장소 안, 재현한 것만 결함)·같은 항목 제외·항목 없으면 종료, 주기와 자율 범위별 마지막 단계, 백그라운드 대기(기다리는 작업을 겹쳐 띄우지 않음), 처리 수 갱신·기록 코멘트, 권장안 기록 자리, 건너뛰기 조건(원칙 충돌 포함)·라벨·남긴 위치, 명령을 하나씩 실행하는 규칙, 종료 때 배포 분기 | (수동) 대조 |
| TC#123 | FR#1 FR#6 | 템플릿·adk `CLAUDE.md` 절차 도구 줄과 자율 범위 절(원칙 충돌 → `needs-owner`, dontAsk·auto), README 명령 표·흐름도·hook 설명이 `/adk:auto` 를 같은 조건으로 가리킴 | (수동) 세 곳 대조 |
| TC#124 | FR#2 D5 D12 NFR#2 | 실제 Claude Code `-p --permission-mode dontAsk --plugin-dir` 세션에서 `.adk/auto` 가 없으면 한 턴에 끝나고, 있으면 Stop hook 이 턴을 이어 가며 이어 간 턴이 시작 때 더하는 `skills` 폴더 Read 규칙으로 `cycle.md` 를 읽는다. `--permission-mode auto` 세션도 `.adk/auto` 가 있으면 init 의 권한 모드가 auto 이고 턴이 이어진다 | (통합) `tests/runtime.sh` → CI `runtime` job (version 을 올린 PR) |

## 부록 — 변경 이력

- GH-96: 완전 자동화 실행 `/adk:auto` (시작·주기·종료), 종료를 막아 이어 가는 Stop hook
- GH-100: auto 모드에서도 이어 감 (데스크톱 앱은 dontAsk 없음). GH-99: 원칙 충돌을 건너뛰기 조건에 추가
