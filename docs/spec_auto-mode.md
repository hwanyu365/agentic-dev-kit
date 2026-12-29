# agentic-dev-kit — 완전 자동화 실행 (`/adk:auto`)

## 1. 개요

- 문서 정보: 작성 2026-12-06 / 기준 커밋 `c8fd00c` (origin/main) / 이슈 GH#96·GH#99·GH#100·GH#102·GH#103·GH#136·GH#137·GH#146
- 기능: 저장소 소유자의 시작 지시 한 번으로 agent 가 백로그를 스펙 → TDD → 검증 → PR → (merge) → 배포까지 승인 없이 반복한다
- 목적 (Why)
  - 자율 범위 `merge` 는 한 이슈를 지시받아 처리하는 단위다 → 이슈가 끝나면 다음 일을 스스로 고르지 않는다.
  - 진행 중 권한 승인 프롬프트·결정 질문에서 멈춘다 → 소유자가 자리를 비우면 그대로 대기한다.

## 2. 목표 및 범위

- In Scope: 스킬 `plugins/adk/skills/auto/` (`SKILL.md`, 주기 절차 `cycle.md`), 플러그인 Stop hook `plugins/adk/hooks/auto-continue.sh`·UserPromptSubmit hook `plugins/adk/hooks/auto-prompt.sh` 와 `hooks.json` 등록, PreCompact hook `plugins/adk/hooks/precompact.sh` 의 백로그 줄, 템플릿·adk `.claude/settings.json` 의 시작 증명 deny, 템플릿·adk `CLAUDE.md` 의 절차 도구 줄과 자율 범위 절, README 명령 표·흐름도·hook 설명, `docs/benchmark.md`, adk `CLAUDE.md` 검증 명령·`test.yml`
- Out of Scope
  - 권한 모드 전환 → agent·스킬은 세션 권한 모드를 바꿀 수 없다. 소유자가 바꾼다 (D3)
  - 세션 밖에서 이어 가기(클라우드 예약 작업, GitHub Actions 로 재시작) → 한 세션 안에서만 이어 간다 (D5)
  - 비용·IAM·Secrets·운영 데이터·자율 범위·성숙도 변경의 사전 승인 → 실행 중에는 하지 않고 이슈로 남긴다 (D4)

## 3. 요구사항

### 3.1 사용자 스토리

- `US#1` 저장소 소유자로서, 자리를 비운 동안에도 agent 가 백로그를 스스로 처리하게 하기 위해, 시작 지시 한 번으로 승인 없이 끝까지 도는 완전 자동화 실행을 원한다 [요구사항] → FR#1~FR#8
- `US#2` 저장소 소유자로서, 묻지 않는 실행이 내 입력 없이 켜지거나 종료 조건 없이 꺼지지 않게 하기 위해, 시작은 내 입력으로만 되고 끝은 항상 사유와 함께 남기를 원한다 [요구사항] → FR#2 FR#7 FR#9 FR#10

### 3.2 기능 요구사항

- `FR#1` [요구사항] 시작 (소유자 결정 2026-12-06: D1·D2·D3)

  ```
  Given ADK 저장소 main 클론의 최상위에서 연 세션이고 자율 범위가 pr 또는 merge 다 → .adk/auto·settings.local.json 은 main 클론의 것이다
  When  소유자가 /adk:auto 시작 을 지시한다
  Then  검토 입력(source: 대상 플랫폼·도메인의 매뉴얼·API·업데이트 기록, run: 대상 SW 실행 방법. 시험 전용 상태(치트·전부 해금 등)면 그 사실과 깨끗한 상태에서 첫 사용부터 돌리는 방법을 함께)을 CLAUDE.md·README·지난 실행 기록에서 찾고 없으면 소유자에게 묻는다
  And   실행에 필요한 허용 규칙(워크트리 상위 폴더의 additionalDirectories 포함) 목록을 보여 승인받고, 승인한 것만 main 클론 .claude/settings.local.json 에 더한다
  And   auto-run·auto·needs-owner·deferred 라벨이 없으면 만들고, auto-run 라벨의 실행 기록 이슈를 만든다
  And   main 클론 .adk/auto 에 처리 수 0·기록 이슈 번호·시작 시각·검토 입력·더한 규칙을 적는다
  And   권한 모드를 dontAsk(CLI) 또는 auto(데스크톱 앱 포함)로 두라고 안내한다
  When  세션이 main 클론 최상위가 아니거나 ADK 저장소가 아니다
  Then  시작하지 않고 알린다
  When  .adk/auto 가 이미 있다
  Then  새로 시작하지 않고 진행 상태를 보여 준다
  When  agent 가 스스로 /adk:auto 를 부르려 한다
  Then  부를 수 없다 → 시작은 소유자 지시만이다
  When  main 클론 .adk/auto-owner 가 없다 (FR#9 의 소유자 입력이 없었음)
  Then  시작하지 않고 소유자가 /adk:auto 시작 을 직접 입력하라고 알린다
  When  소유자가 허용 규칙을 승인하지 않아 시작을 그만둔다
  Then  .adk/auto 에 end=cancel 을 적는다 (FR#7)
  ```

- `FR#2` [요구사항] 멈추지 않고 이어 가기 (소유자 결정 2026-12-06: D5·D12, GH#102·GH#103: D14·D15·D17, GH#137: D21)

  ```
  Given ADK 저장소이고 main 클론에 .adk/auto-owner(FR#9)와 end= 줄이 없는 .adk/auto 가 있다
  When  권한 모드가 dontAsk 또는 auto 인 세션에서 agent 가 턴을 끝내려 하고, 실행 중인 백그라운드 작업이 없다
  Then  Stop hook 이 종료를 막고 처리 수와 주기 절차 파일 경로를 담은 이유를 돌려준다
  And   .adk/auto-owner 에 실행이 시작됐다는 표시(running=1)를 남긴다
  When  실행 중인 백그라운드 작업이 모두 허용 목록 안이다: 종류 subagent·workflow, 또는 종류 shell 이고 명령이 gh pr checks <번호> --watch [--fail-fast]·gh run watch <번호> [--exit-status]
  Then  종료를 막지 않는다 → 그 완료 알림이 다음 턴을 연다
  When  허용 목록 밖 백그라운드 작업이 하나라도 실행 중이다 (종류·명령을 읽지 못한 항목, 명령이 붙은 subagent·workflow, 객체가 아닌 원소, 항목 안의 중첩 객체·배열, 닫히지 않은 문자열 포함)
  Then  종료를 막고, 이유에 끝나지 않는 작업은 멈추고 결과를 기다리려면 허용된 대기 명령으로 기다리라고 적는다
  And   이유에 처음 허용 목록 밖으로 판정한 작업의 종류·상태·명령(형식 오류면 그 형식)을 적는다
  When  권한 모드가 dontAsk·auto 가 아니다 (default·acceptEdits·plan·bypassPermissions)
  Then  종료를 막지 않고 dontAsk 또는 auto 로 바꾸라는 안내만 보인다
  When  .adk/auto-owner 에 running=1 이 있는데 .adk/auto 가 없고, 권한 모드가 dontAsk 또는 auto 다
  Then  종료를 막고, 이유에 종료하려면 주기 절차의 종료 절차대로 .adk/auto 에 end= 를 남기라고 적는다
  When  .adk/auto 에 end=no-items 가 있고, 권한 모드가 dontAsk 또는 auto 이고, 열린 이슈 중 needs-owner·auto-run·deferred 라벨이 없는 이슈가 있다 (gh 로 조회)
  Then  end=no-items 줄을 지우고 종료를 막는다. 이유에 그 이슈 번호와, 주기 절차 1 대로 이어 가며 needs-owner 는 건너뛰기 조건일 때만·deferred 는 소유자 결정이 있을 때만 단다고 적는다
  When  그 조회가 실패한다 (gh 없음·인증·네트워크)
  Then  종료를 막지 않고, 남은 일을 확인하지 못했다는 안내를 보인다
  When  .adk/auto 에 end= 줄이 있다 (위 block 경우 제외)
  Then  .adk/auto-owner 를 지우고 종료를 막지 않는다
  When  .adk/auto-owner 가 없거나, running=1 없이 .adk/auto 가 없거나(시작 절차 중), ADK 저장소가 아니거나, hook 입력을 읽지 못한다
  Then  아무것도 하지 않는다
  ```

- `FR#3` [요구사항] 백로그 순서와 검토 (소유자 결정 2026-12-06: D6, 2026-12-08: D20, GH#137)

  ```
  Given 실행 중이다
  When  다음 작업을 고른다
  Then  진행 중인 이슈(브랜치·워크트리·PR 이 있음)를 먼저 잇고, 그다음 열린 Dependabot PR(/adk:deps) → needs-owner·auto-run·deferred 라벨이 없는 열린 이슈 중 오래된 것 순서로 고른다
  And   후보는 매번 이슈 목록 조회 결과로 다시 센다 → 요약·handoff 에 적힌 분류(보류·건너뜀)로 거르지 않는다
  And   PreCompact hook 은 압축 요약 지시에 백로그 분류를 요약하지 말고 조회로 다시 세라는 줄을 넣는다
  When  소유자가 세션에서 이슈 범위 결정(뒤로 미룸 등)을 내린다
  Then  그 이슈에 deferred 라벨과 소유자 결정·날짜를 적은 코멘트를 남긴다 → 거르는 근거가 라벨로만 남는다
  When  고를 것이 없다
  Then  조회한 후보 0건과 라벨별 제외 이슈 번호를 실행 기록에 남기고 검토한다: 외부 자료(source)와 지금 기능의 대조, 대상 SW 를 run 대로 실행해 기능을 구동한 관측, 저장소 안 확인(스펙과 동작 대조, 개발 브랜치 CI 실패, 스펙의 미확인 항목 태그, handoff 보류 후보, 지난 리뷰 Nits)으로 신규 기능·개선점·결함을 찾는다
  And   결함은 실행·테스트로 재현한 것만 결함으로 등록한다
  And   찾은 항목을 auto 라벨 이슈로 등록하고 바로 그 이슈로 진행한다
  And   열린 이슈(needs-owner 포함)·최근 닫힌 이슈와 같은 항목은 새로 등록하지 않는다 → 건너뛴 항목·소유자가 닫은 항목이 다시 올라오지 않는다
  And   source·run 이 비어 있으면 그 검토는 건너뛰고 실행 기록에 적는다
  And   run 이 있으면 깨끗한 상태에서 첫 사용부터 끝까지 가는 흐름을 하나 이상 실제로 돌린다 → 시험 전용 상태만으로는 새 사용자 흐름의 문제를 보지 못한다
  And   축(외부 자료·실행·저장소 안)마다 본 것·돌린 시나리오·결과를 실행 기록에 남긴다
  When  검토 후 등록할 항목이 없다
  Then  그 검토 근거가 실행 기록에 있을 때만 종료한다 (FR#7)
  ```

- `FR#4` [요구사항] 주기 (소유자 결정 2026-12-06: D2)

  ```
  Given 고른 이슈
  Then  /adk:spec → /adk:tdd → /adk:verify → /adk:ship 을 거치고, ship 의 마지막 단계는 자율 범위 값대로다 (merge: 머지 방식(CLAUDE.md GIT 절)으로 merge, pr: ready 후 실행 기록에 남기고 다음 이슈)
  And   CI·리뷰 대기는 백그라운드 명령으로 기다린다
  And   그 밖의 오래 걸리는 명령은 앞에서 돌리고, 그동안 할 일이 남아 있으면 백그라운드 명령 대신 서브에이전트에 맡겨 결과를 보고받는다
  And   앞에서 돌리는 명령은 시간 한도를 최대로 지정하고, 한도를 넘으면 나눠 돌리며, 나눌 수 없으면 필요한 한도 값을 적고 건너뛴다
  And   이슈 하나가 끝나면 처리 수를 1 올리고 실행 기록 이슈에 결과·PR·고른 권장안·건너뛴 것·진행 기록(있으면)을 코멘트하고 handoff 를 갱신한다 → 압축·세션 교체 뒤에도 이어 간다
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
  And   handoff 를 갱신하고, .adk/auto 에 적힌 규칙만 settings.local.json 에서 지우고, 마지막으로 .adk/auto 에 end=<owner|no-items> 를 적는다 → Stop hook 이 .adk/auto-owner 를 지운다. no-items 는 처리할 열린 이슈가 없을 때만 받는다 (FR#2)
  And   .adk/auto 를 지우지 않는다 → 지워진 상태 파일은 종료가 아니라 이어 가기 대상이다
  When  settings.local.json 쓰기가 권한으로 거부된다 (.claude 보호 경로)
  Then  지울 규칙을 보고에 적고 end= 는 적는다
  And   권한 모드를 원래대로 돌리라고 안내한다
  ```

- `FR#8` [요구사항] 배포 (소유자 결정 2026-12-06: D7)

  ```
  Given 종료 단계이고 이번 실행에서 개발 브랜치에 merge 된 변경이 있다
  Then  CLAUDE.md 에 배포 절이 있으면 그 절대로, 없으면 /adk:release 절차대로 한 번 배포한다. 노트 확인은 받지 않고 노트를 실행 기록에 남긴다
  When  /adk:release 1-1 의 확인하지 않은 수동 TC 가 남거나, 배포가 운영 환경 변경이다
  Then  배포하지 않고 사유를 실행 기록과 needs-owner 이슈로 남긴다
  ```

- `FR#9` [요구사항] 시작 증명 (소유자 결정 2026-12-06: D14, GH#102, 2026-12-08: D19, GH#136)

  ```
  Given ADK 저장소다
  When  소유자가 입력한 프롬프트 원문이 /adk:auto 시작 으로 시작하고, 시작 뒤가 원문 끝이거나 공백·문장부호다 (앞·낱말 사이 공백 수는 달라도 됨, 덧붙인 지시 포함)
  Then  UserPromptSubmit hook 이 main 클론 .adk/auto-owner 를 새로 쓴다 (시작 시각)
  And   end= 줄이 있는 .adk/auto(끝난 실행의 기록)는 지운다 → 시작 절차 중 Stop hook 이 그 end= 를 보고 새 증명을 지우지 않는다. end= 없는 .adk/auto 는 그대로 둔다
  When  원문이 같은 규칙으로 /adk:auto 종료 다
  Then  hook 이 .adk/auto-owner 를 지운다 → 그 뒤 Stop hook 은 이어 가지 않는다
  When  원문이 그 밖이거나(시작·종료 뒤에 글자가 바로 붙음, 다른 글 안에 섞임 포함), ADK 저장소가 아니거나, hook 입력을 읽지 못한다
  Then  .adk/auto-owner 를 만들거나 지우지 않는다
  And   템플릿·adk .claude/settings.json deny 의 Edit(//**/.adk/auto-owner) 가 세션의 파일 도구와 Claude Code 가 분석하는 Bash 쓰기(리다이렉트·tee·sed 등)를 모든 권한 모드에서 막는다
  ```

- `FR#10` [요구사항] 입력 시점의 권한 모드 알림 (소유자 결정 2026-12-06: D16, GH#103)

  ```
  Given ADK 저장소이고 .adk/auto-owner 와 end= 줄이 없는 .adk/auto 가 있다 (실행 중)
  When  소유자가 /adk:auto 로 시작하지 않는 프롬프트를 입력하고 권한 모드가 dontAsk·auto 가 아니다
  Then  UserPromptSubmit hook 이 세션 문맥에 "이 모드에서는 이어 가지 않는다 → 작업 전에 소유자에게 모드를 dontAsk 또는 auto 로 바꾸라고 먼저 알려라" 를 넣는다
  When  권한 모드가 dontAsk·auto 이거나, 실행 중이 아니거나, 프롬프트가 /adk:auto 로 시작한다
  Then  문맥을 넣지 않는다
  ```

### 3.3 비기능 요구사항

- `NFR#1` [요구사항] Stop·UserPromptSubmit hook 은 POSIX sh·POSIX 기본 도구(sed·grep·tr·head·dirname·awk·date·mkdir·rm·mv)와 git 만 쓰고(Stop hook 의 end=no-items 확인만 gh 를 쓰고, 없으면 조회 실패로 다룬다) GNU·BSD 어느 쪽에서도 같게 동작한다 → 적용 저장소 OS 에서 추가 설치 없이 돈다.
- `NFR#2` [요구사항] 승인 대기 없이 이어 가는 모드에서만 이어 가고, 막는 장치는 바꾸지 않는다 (D12).
  - 실행은 dontAsk·auto 모드에서만 이어 간다 → 두 모드 모두 일상 호출을 묻지 않는다.
    - dontAsk: 허용 규칙 밖 호출은 거부된다.
    - auto: 허용 규칙 밖 호출은 분류기가 허용·거부한다 → 허용 목록이 유일한 경계가 아니다 (막지 못하는 범위). 분류기가 연속 3회·모두 20회 막으면 승인 프롬프트로 돌아가 소유자를 기다린다.
  - `bypassPermissions` 에서는 이어 가지 않고, deny 규칙·커밋·merge 게이트를 바꾸지 않는다 → 두 모드 모두 이 장치가 그대로 막는다.
  - 더하는 허용 규칙은 소유자가 시작 때 승인한 것뿐이고, 종료 때 그 규칙만 지운다.
- `NFR#3` [요구사항] 막지 못하는 범위를 스킬 문서에 적는다 (GH#102·GH#103)
  - 시작 증명: Claude Code 가 분석하지 못하는 쓰기(`python -c`·스크립트 파일 안의 쓰기), 세션 밖 사람·프로세스가 만든 파일
  - 종료: 세션이 `end=` 를 사실과 다르게 쓰는 것, `rm` 등으로 `.adk/auto-owner` 를 지우는 것(Edit deny 가 `rm` 을 검사하는지는 공식 문서로 확정되지 않음)
  - Stop hook 이 돌지 않는 종료(사용자 중단·API 오류·한도·앱 종료), 도구 호출 없는 연속 block 8회 상한(`CLAUDE_CODE_STOP_HOOK_BLOCK_CAP`)
    - 도구를 부르면 상한을 처음부터 다시 센다 → 진행할 수 없는 상태를 이어 갈 때마다 도구로 다시 확인하는 세션은 이 상한으로 끝나지 않는다. 소유자가 `/adk:auto 종료` 로 멈춘다.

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
| D14 | 실행은 소유자 입력 원문을 받은 UserPromptSubmit hook 이 만든 `.adk/auto-owner` 가 있을 때만 이어 가고, 세션의 쓰기는 deny `Edit(//**/.adk/auto-owner)` 로 막는다 [FR#2 FR#9] (소유자 결정 2026-12-06, GH#102) | 막지 못하는 범위로 문서에만 적기, 세션이 쓰는 `.adk/auto` 하나로 판정 | 사용자 입력 원문은 hook 만 받는다 → 일반 도구 호출로 시작 증명을 만들 수 없다. deny 는 bypassPermissions 를 포함한 모든 모드에서 allow 보다 먼저 적용된다(공식 문서 permissions). `.adk/auto` 는 세션이 처리 수·규칙을 갱신해야 하므로 증명과 나눈다 |
| D15 | 백그라운드 작업 예외는 허용 목록(종류 subagent·workflow, shell 은 `gh pr checks <번호> --watch`·`gh run watch <번호>`)으로 좁힌다 [FR#2] (소유자 결정 2026-12-06, GH#103) | 작업이 있어도 항상 block(포그라운드 대기), 그대로 | 스스로 끝나는 대기만 남겨 완료 알림으로 이어 가는 D5 를 유지한다. hook 입력의 작업 항목에는 시작 시각 필드가 없다(공식 문서 hooks) → 경과 시간 기준은 쓸 수 없다. 항상 block 하면 포그라운드 대기가 10분 상한에 걸려 반복 호출이 는다. 종료 상태(completed·failed·killed·stopped·cancelled)로 표시된 항목은 실행 중으로 세지 않는다 |
| D16 | 권한 모드는 소유자 입력 시점에 UserPromptSubmit hook 이 세션에 알리고, bypassPermissions 는 계속 이어 가지 않는다 [FR#10] (소유자 결정 2026-12-06, GH#103) | bypassPermissions 도 이어 감, 그대로 | 스킬은 세션 권한 모드를 알 수 없고 Stop hook 의 안내는 세션이 아니라 사용자에게만 보인다 → 소유자가 자리에 있는 입력 턴에 세션이 먼저 알려야 바로 고친다. D12 의 bypass 제외는 유지한다 |
| D17 | 종료는 `.adk/auto` 의 `end=<사유>` 로 하고, 시작 허용 규칙의 `rm` 은 뺀다. `.adk/auto-owner` 의 `running=1` 은 Stop hook 이 처음 이어 갈 때 남긴다 [FR#1 FR#2 FR#7] (소유자 결정 2026-12-06, GH#103) | 그대로(파일 삭제 = 종료) | 파일을 지우는 실수·우회로는 빠져나갈 수 없고, 종료는 사유가 기록된 의도적 행위가 된다. `running=1` 이 없으면 상태 파일이 아직 없는 시작 절차 중(허용 규칙 승인 대기)이다 → 그때는 막지 않는다 |
| D18 | 허용 목록 밖 판정 때 처음 걸린 작업의 종류·상태·명령을 이유에 적는다 [FR#2] (자동 실행 권장안 2026-12-07, GH#119) | 판정 기준을 넓힘(상태·종류 추가) | 문서가 `status` 값 목록을 정하지 않고 `type` 은 예시만 든다 → 실제 입력을 보기 전에 허용 목록을 넓히면 근거 없는 예외가 된다. 판정은 그대로 두고 관측부터 한다 |
| D19 | 시작·종료 뒤에 공백·문장부호로 나뉜 글을 덧붙여도 시작·종료로 읽는다. 덧붙인 글은 스킬 인자로 받아 실행 방향으로 쓴다 [FR#9] (소유자 결정 2026-12-08, GH#136) | 정확 일치만 인정하고 덧붙인 입력에 안내 | 증명을 만드는 주체는 그대로 소유자 입력이다(세션은 UserPromptSubmit 을 만들 수 없다) → 넓혀도 누가 시작하는가는 바뀌지 않는다. 시작과 함께 방향을 주는 입력이 조용히 무시되지 않는다. 대가: `시작 안 함` 처럼 공백 뒤 부정도 시작으로 읽는다. 종료는 멈추는 방향이라 잘못 읽혀도 실행이 멈출 뿐이다 |
| D20 | 세션의 자체 종료(`end=no-items`)는 유지하고, 거를 이슈는 `deferred` 라벨로만 남기며 검토는 근거 기록과 새 사용자 흐름 실행을 거쳐야 종료할 수 있다 [FR#1 FR#3] (소유자 결정 2026-12-08, GH#137. 라벨 이름은 agent 기본값) | 자체 종료 제거(종료는 소유자 지시만) | D6 의 종료 조건은 그대로 둔다. 문제는 종료 자체가 아니라 근거 없이 백로그를 비었다고 보고 얕은 검토로 끝내는 것 → 거르는 근거를 조회 가능한 라벨로, 종료 근거를 실행 기록으로 남긴다 |
| D21 | 세션이 쓴 `end=no-items` 는 Stop hook 이 열린 이슈를 조회해 거르는 라벨이 없는 이슈가 남았으면 지우고 이어 간다. 조회 실패면 종료를 받고 안내만 한다 [FR#2 NFR#1] (소유자 지시 2026-12-08: 일을 남긴 채 끝내는 것은 결함, GH#137. 조회 실패 처리는 agent 기본값) | 절차 문서 규칙만(cycle.md), 조회 실패도 block | 문서 규칙은 압축 뒤 요약을 믿는 세션이 그대로 어긴다 → 종료 직전에 조회로 확인해야 막힌다. 조회 실패를 block 하면 gh 가 없는 환경에서 실행이 끝나지 않는다 |

## 7. 테스트 및 검증 기준

| TC | 대상 | Then | 비고 |
| --- | --- | --- | --- |
| TC#118 | FR#2 NFR#1 | Stop hook: ADK 저장소 + `.adk/auto-owner` + `.adk/auto` + `permission_mode` dontAsk 또는 auto + 백그라운드 작업 없음(키 없음·빈 배열)이면 `decision` block JSON 이고 이유에 처리 수와 주기 절차 경로가 있음. `stop_hook_active` 가 true 여도 block | `tests/auto-continue.test.sh` |
| TC#119 | FR#2 | Stop hook: `.adk/auto-owner` 없음(`.adk/auto` 만 있음 포함), `running=1` 없이 `.adk/auto` 없음, ADK 저장소 아님(`## 자율 범위` 없음), 허용 목록 안 백그라운드 작업만 있음(한 줄·여러 줄 JSON), 입력 읽기 실패면 출력 없이 종료 코드 0. dontAsk·auto 가 아니면(default·acceptEdits·plan·bypassPermissions·키 없음) block 없이 모드 안내만 | `tests/auto-continue.test.sh` |
| TC#120 | FR#2 FR#9 | Stop·UserPromptSubmit hook: 세션 cwd 가 링크된 워크트리여도 main 클론의 `.adk/auto`·`.adk/auto-owner` 를 본다 | `tests/auto-continue.test.sh` |
| TC#121 | FR#1 FR#7 NFR#2 NFR#3 D10 D17 D19 D20 | `skills/auto/SKILL.md`: `disable-model-invocation`, 시작 전 확인(최상위·ADK·이미 실행 중), 검토 입력(source·run, 시험 전용 상태면 깨끗한 실행 방법 함께) 정하기, `시작` 뒤 덧붙인 지시를 실행 방향으로 쓰고 기록 이슈에 남김(D19), 시작 증명(`.adk/auto-owner`) 없으면 시작 안 함·취소는 `end=cancel`, 허용 규칙 승인·기록(`.adk` 편집은 절대 경로, `rm` 규칙 없음, 플러그인 `skills` 읽기 규칙은 버전 폴더를 `*` 로, push 는 작업 브랜치 패턴, 막지 못하는 범위 표시)·종료 때 그 규칙만 제거·거부 시 보고, 라벨(`deferred` 포함)·기록 이슈, `.adk/auto` 항목, dontAsk·auto 안내와 auto 의 막지 못하는 범위, NFR#3 의 막지 못하는 범위, 종료 절차가 cycle.md 4 를 가리킴 | (수동) 대조 |
| TC#122 | FR#3 FR#4 FR#5 FR#6 FR#7 FR#8 D15 D20 | `skills/auto/cycle.md`: 백로그 순서(`deferred` 제외, 매번 조회로 다시 셈, 소유자 범위 결정은 `deferred` 라벨·코멘트, 후보 0건과 제외 번호 기록)와 검토(새 사용자 흐름 실행, 축마다 근거 기록, 근거 없이 종료하지 않음, 외부 자료·대상 실행·저장소 안, 재현한 것만 결함)·같은 항목 제외·항목 없으면 종료, 주기와 자율 범위별 마지막 단계, 백그라운드 대기(허용된 대기 명령만, 기다리는 작업을 겹쳐 띄우지 않음, 끝나지 않는 작업은 멈춤, 오래 걸리는 명령을 뒤에서 돌릴 때는 서브에이전트, 앞에서 돌릴 때의 시간 한도와 넘을 때의 처리), 처리 수 갱신·기록 코멘트(진행 기록 포함), 권장안 기록 자리, 건너뛰기 조건(원칙 충돌 포함)·라벨·남긴 위치, 명령을 하나씩 실행하는 규칙, 종료 때 배포 분기, 종료는 `.adk/auto` 를 지우지 않고 `end=` 기록 | (수동) 대조 |
| TC#123 | FR#1 FR#6 | 템플릿·adk `CLAUDE.md` 절차 도구 줄과 자율 범위 절(원칙 충돌 → `needs-owner`, dontAsk·auto), README 명령 표·흐름도·hook 설명이 `/adk:auto` 를 같은 조건으로 가리킴 | (수동) 세 곳 대조 |
| TC#124 | FR#2 D5 D12 NFR#2 | 실제 Claude Code `-p --permission-mode dontAsk --plugin-dir` 세션에서 `.adk/auto` 가 없으면 한 턴에 끝나고, 있으면 Stop hook 이 턴을 이어 가며 이어 간 턴이 시작 때 더하는 `skills` 폴더 Read 규칙으로 `cycle.md` 를 읽는다. `--permission-mode auto` 세션도 `.adk/auto` 가 있으면 init 의 권한 모드가 auto 이고 턴이 이어진다. 이어 가는 세션은 턴 수(`--max-turns`)로 묶고, 실패하면 종료 코드·결과 종류·부른 도구 이름을 남긴다 | (통합) `tests/runtime.sh` → CI `runtime` job (version 을 올린 PR) |
| TC#125 | FR#2 D15 | Stop hook 백그라운드 판정: subagent·workflow, 허용 대기 명령(`gh pr checks 12 --watch`·`gh run watch 345 --exit-status`)만 있으면 무출력 0. 허용 밖 shell 명령(`until … tasklist …`·`gh pr checks 12`·명령에 이스케이프 따옴표), 종류 monitor·모르는 종류·종류 없음, 명령 없는 shell, 명령이 붙은 subagent, 항목 안의 중첩 객체, 객체가 아닌 원소, 닫히지 않은 문자열, 허용 작업과 섞인 허용 밖 작업이면 block 이고 이유에 대기 명령 안내. 종료 상태 항목만 있으면 작업 없음과 같음. 다른 필드 문자열 안의 `"type"`·`"command"` 글자는 판정에 쓰지 않음 | `tests/auto-continue.test.sh` |
| TC#126 | FR#2 FR#7 D17 | Stop hook 종료 판정: `.adk/auto` 에 `end=` 가 있으면 `.adk/auto-owner` 를 지우고 무출력 0. `running=1` 이 있는데 `.adk/auto` 가 없으면 dontAsk·auto 에서 block 이고 이유에 `end=` 안내. 처음 block 할 때 `.adk/auto-owner` 에 `running=1` 이 한 줄 남고 다시 block 해도 늘지 않음 | `tests/auto-continue.test.sh` |
| TC#127 | FR#9 NFR#1 | UserPromptSubmit hook: 원문 `/adk:auto 시작`(공백 수 달라도 됨, `/adk:auto 시작 x`·`시작. 기획부터`·`시작,x`·JSON 이스케이프 줄바꿈 `시작\n기획부터` 처럼 공백·문장부호 뒤에 덧붙여도 됨)이면 main 클론 `.adk/auto-owner` 를 새로 쓰고(이전 `running=1` 지움) `end=` 가 있는 `.adk/auto` 만 지워 그 뒤 Stop 이 증명을 지우지 않으며, `/adk:auto 종료`·`/adk:auto 종료. 그만` 이면 지운다. `/adk:auto 시작해`·`/adk:auto 시작하지마`·`/adk:auto 종료하지 말고`·`please /adk:auto 시작`·다른 키의 같은 글자·ADK 저장소 아님·입력 없음·JSON 아님이면 만들거나 지우지 않음. 출력이 있으면 JSON 이고 종료 코드 0 | `tests/auto-continue.test.sh` |
| TC#128 | FR#10 | UserPromptSubmit hook: 실행 중이고 모드가 default·acceptEdits·plan·bypassPermissions·키 없음이면 `additionalContext` 에 모드 안내. dontAsk·auto, `/adk:auto` 로 시작하는 프롬프트, `.adk/auto-owner` 없음, `.adk/auto` 에 `end=` 있음이면 무출력 | `tests/auto-continue.test.sh` |
| TC#129 | FR#9 D14 | 템플릿·adk `.claude/settings.json` deny 에 `Edit(//**/.adk/auto-owner)` 가 있음. 실제 Claude Code bypassPermissions 세션에서 Write 도구와 `printf … > .adk/auto-owner` 로 그 파일을 만들지 못하고(대조군: 같은 방법으로 `.adk/other` 는 만들어짐), `--plugin-dir` 세션에 `/adk:auto 종료` 를 입력하면 있던 `.adk/auto-owner` 가 없어짐 | `tests/auto-continue.test.sh` (deny 항목) · (통합) `tests/runtime.sh` → CI `runtime` job (version 을 올린 PR) |
| TC#139 | FR#2 D18 | Stop hook: 허용 밖 작업(모르는 종류·종료 아닌 상태, 허용 밖 shell 명령)이면 이유에 그 작업의 `type=`·`status=`·명령이 있고 이유가 JSON 으로 파싱됨. 따옴표·역슬래시·한글이 든 명령도 파싱됨. 중첩 값·닫히지 않은 문자열이면 형식 오류를 적음. 허용 작업 뒤의 허용 밖 작업이면 허용 밖 작업을 적음 | `tests/auto-continue.test.sh` |
| TC#157 | FR#3 D20 | PreCompact hook: ADK 저장소면 압축 요약 지시에 백로그 분류를 요약하지 않고 조회로 다시 세라는 줄이 있음. ADK 저장소가 아니면 무출력 | `tests/precompact.test.sh` |
| TC#158 | FR#2 D21 | Stop hook: `end=no-items` 이고 dontAsk·auto 일 때 조회 결과에 제외 라벨(needs-owner·auto-run·deferred, 여러 라벨 중 하나 포함) 없는 이슈가 있으면 block 이고 이유에 그 번호, JSON 파싱됨, `end=` 줄만 지워지고 다른 줄·`.adk/auto-owner` 는 남음. 제외 라벨 이슈만 남음·`end=owner`·default 모드면 무출력(또는 모드 안내)으로 `.adk/auto-owner` 를 지움. 조회 실패면 `systemMessage` 안내, block 없음, `.adk/auto-owner` 지움 | `tests/auto-continue.test.sh` |

## 부록 — 변경 이력

- GH-96: 완전 자동화 실행 `/adk:auto` (시작·주기·종료), 종료를 막아 이어 가는 Stop hook
- GH-100: auto 모드에서도 이어 감 (데스크톱 앱은 dontAsk 없음). GH-99: 원칙 충돌을 건너뛰기 조건에 추가
- GH-102·GH-103: 소유자 입력 시작 증명(`.adk/auto-owner`), 백그라운드 작업 허용 목록, 입력 시점 모드 알림, `end=` 종료 기록
- GH-119: Stop hook 이 허용 목록 밖으로 판정한 작업을 이유에 적음
- GH-125: 개발 브랜치·머지 방식 서술을 cycle.md 와 맞춤
- GH-136: 시작·종료 뒤에 덧붙인 지시를 허용
- GH-137: Stop hook 이 처리할 이슈가 남은 `end=no-items` 를 거부, `deferred` 라벨로만 거르기, 매 주기 후보 재조회, 검토 근거·새 사용자 흐름 실행 뒤에만 자체 종료
- GH-146: 오래 걸리는 명령을 뒤에서 돌릴 때 서브에이전트에 맡김, 실행 기록에 진행 기록
