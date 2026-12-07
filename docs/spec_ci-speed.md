# agentic-dev-kit — 검증 반복 제거와 검증 시간 신호

## 1. 개요

- 문서 정보: 작성 2026-12-08 / 기준 커밋 `696d61b` (origin/main) / 이슈 GH#132
- 기능: 같은 트리를 다시 검증하지 않고, 변경과 무관한 검사를 건너뛰고, 검증이 느려지면 드러낸다
- 목적 (Why)
  - adk 배포 한 번(version PR → merge → tag)에 30분 이상 걸림 → PR CI 의 결과를 main push 가 같은 트리로 다시 만든다
  - 템플릿은 PR `ci.yml` → 개발 브랜치 push `ci.yml` → 태그 `release.yml` 이 같은 검증 명령을 세 번 돌린다
  - adk mutation 은 변경과 무관하게 198행 전체를 돌리고, 잡힌 행도 테스트 파일을 끝까지 돌린다 (PR·push 마다 9~11분)
  - 로컬 검증은 서로 독립인 테스트 파일을 하나씩 돌린다 → 코어가 많은 PC 에서도 같은 시간이 걸린다
  - 검증 시간이 늘어도 아무 신호가 없다 → 느려진 테스트를 만든 변경이 그대로 merge 된다
  - 커밋·merge 게이트 hook 은 모든 Bash 명령 직전에 돈다 → Windows 에서 각각 약 0.3초이고, 그 절반이 명령 해석과 무관한 보조 프로세스다

## 2. 목표 및 범위

- In Scope
  - 템플릿 `.github/ci-reuse.sh`, 템플릿 `ci.yml`·`release.yml`, adk `test.yml`
  - adk `tests/mutation.sh`·`tests/mutation-needed.sh`·`tests/run-all.sh`, mutation 대상 테스트 파일의 fail-fast
  - 템플릿·adk `verify.sh` 의 검증 시간 기록, 템플릿 `.claude/hooks/verify-time.sh`
  - 템플릿·adk `CLAUDE.md` 원칙 문구, adk `CLAUDE.md` 검증·배포 절, `/adk:verify`·`/adk:tdd`
  - 템플릿·adk `.claude/hooks/` 의 커밋·merge 게이트 공통 경로(`hook-lib.sh`, `commit-gate.sh`, `merge-gate.sh` 의 해석 단계)
  - `README.md` 의 파일 표·명령 표
  - 로컬 리뷰·스펙 대조 agent(`adk:reviewer`·`adk:spec-verifier`)의 정의, 읽기 전용 hook(`plugins/adk/hooks/readonly-agent.sh`) 허용 목록, 리뷰 기준(`skills/ship/review.md`), `/adk:ship`·`/adk:verify` 의 작업 메시지
  - 템플릿·adk `verify.sh` 의 같은 트리 판정과 `--full`
- Out of Scope
  - 리뷰 agent 의 모델·effort → 리뷰 품질 판단이라 저장소 소유자가 따로 정한다
  - 적용 저장소의 검증 명령(`{{VERIFY_CMD}}`) 병렬화 → 명령 사이 의존을 템플릿이 알 수 없다. 느려짐은 FR#6 신호로 드러내고 그 저장소에서 고친다
  - macOS 러너 대기 시간 → GitHub 러너 배정이라 workflow 로 줄일 수 없다

## 3. 요구사항

- `US#1` [요구사항] 저장소 소유자로서, PR·merge·배포를 기다리지 않도록, 한 번 통과한 트리는 다시 검증하지 않고 변경과 무관한 검사는 돌리지 않기를 원한다. → FR#1~FR#5
- `US#2` [요구사항] 저장소 소유자로서, 테스트가 느려진 채 쌓이지 않도록, 검증 시간이 늘면 agent 가 그 사실을 보고 원인을 다루기를 원한다. → FR#6, FR#7
- `US#3` [요구사항] 저장소 소유자로서, 세션의 명령마다 기다리지 않도록, 모든 Bash 명령 직전에 도는 게이트 hook 이 판정에 필요한 만큼만 시간을 쓰기를 원한다. → FR#8
- `US#4` [요구사항] 저장소 소유자로서, 로컬 검증·리뷰를 기다리지 않도록, 앞 단계가 확인한 것을 뒤 단계가 다시 돌리지 않기를 원한다. → FR#9~FR#11
- `FR#1` [요구사항] 개발 브랜치 push 의 CI 는 그 커밋의 트리가 "검증 check 가 성공한 커밋" 의 트리와 같으면 검사를 건너뛰고 성공으로 끝난다.

  ```
  Given 개발 브랜치에 merge 된 커밋 C 의 트리가 merge 된 PR 의 head H 트리와 같고, H 의 검증 check 가 성공이다
  When  C 의 push 로 CI 가 돈다
  Then  검사 step·job 을 건너뛰고 검증 check 는 성공으로 끝나며, 건너뛴 근거(H)를 notice 로 남긴다
  ```

  - 후보: 그 커밋 자신, 그 커밋과 연결된 merge 된 PR 의 head (트리 일치가 함께 필요하다)
  - 검증 check: GitHub Actions 앱이 만든 같은 이름의 check run. 같은 이름이 여럿이면 모두 성공이어야 한다
  - 판정할 수 없으면(조회 오류, 후보 없음, 트리 다름, check 없음·진행 중·실패) 지금처럼 전체를 돈다 (NFR#1)
  - PR 이벤트는 항상 전체를 돈다
  - 검사는 판정 출력이 `false` 일 때만 건너뛴다 → 출력이 비거나 판정 job 이 실패하면 돈다 (NFR#1)
  - adk 필수 check `test` 는 push 이벤트이고 판정이 `false` 일 때만 건너뛴 job 을 성공으로 받는다
  - 건너뛴 job 아래의 job(adk `tag`)은 상태 함수(`!cancelled()`)와 바로 위 job 의 결과로 조건을 쓴다 → 암묵 `success()` 는 위쪽 skipped 로 거짓이 되어 배포 태그가 빠진다
- `FR#2` [요구사항] 템플릿 `release.yml` 은 태그 커밋에 FR#1 판정이 성공이면 검증 명령을 건너뛰고 빌드·배포 단계로 간다. 판정하지 못하면 검증 명령을 돈다.
- `FR#3` [요구사항] adk PR 에서 바뀐 파일이 모두 mutation 과 무관한 경로(`docs/`, 루트 `README.md`·`CLAUDE.md`, `plugins/adk/.claude-plugin/plugin.json`)이면 mutation 을 건너뛰고 성공으로 끝난다.
  - 바뀐 파일을 구하지 못하거나 바뀐 파일이 없으면 mutation 을 돈다 (NFR#1)
  - 경로는 mutation 대상 파일·테스트가 읽지 않는 것만 둔다 → 템플릿·스킬 문서는 리뷰 기준 테스트가 읽으므로 넣지 않는다
- `FR#4` [요구사항] adk mutation 은 행을 러너 여럿으로 나누고, 잡힌 행은 첫 실패에서 끝낸다.
  - `MUTATION_SHARD=i/n` 이면 (행 번호 - 1) 을 n 으로 나눈 나머지가 i 인 행만 돈다. 형식이 틀리면(0 ≤ i < n 아님) 종료 코드 2 로 실패한다 (NFR#1)
  - 원본 확인(테스트가 원본에서 통과하는지)은 그 러너가 맡은 행의 테스트만, 작업자 수만큼 병렬로 돈다
  - mutation 이 부르는 테스트에는 `MUTATION_SHARD` 를 넘기지 않는다 → 테스트가 다시 부르는 mutation 실행의 행이 걸러지지 않는다
  - mutation 이 부르는 테스트에는 `ADK_FAIL_FAST=1` 을 준다 → mutation 목록이 가리키는 테스트 파일은 그 값이 있으면 첫 실패에서 종료 코드 1 로 끝난다
- `FR#5` [요구사항] adk 검증 명령의 `tests/*.test.sh` 는 `tests/run-all.sh` 가 병렬로 돈다.
  - 작업자 수는 `TEST_JOBS`(기본 CPU 수). 파일마다 출력을 모아 파일 이름과 함께 낸다
  - 하나라도 실패하면 실패하고, 실패한 파일 이름을 마지막에 다시 적는다
  - 테스트 파일이 하나도 없으면 실패한다 (NFR#1)
  - CI `sh` job 도 같은 명령을 쓴다 → 검증 명령은 하나다
  - 테스트가 jq 실행만을 위해 부르는 GitHub API 응답은 디스크 캐시로 재사용한다 (`gh api --cache`) → 같은 응답을 사례마다 네트워크로 다시 받지 않는다
- `FR#6` [요구사항] 템플릿·adk `verify.sh` 는 검증 명령 전체 실행 시간을 기록하고, 직전 기록보다 크게 늘면 경고한다.
  - 기록 위치는 저장소 공통 git 디렉터리 → 워크트리가 바뀌어도 직전 기록을 비교한다
  - 경고 조건: 이번 시간이 직전의 1.5배를 넘고 30초 이상 늘었다 (`.claude/hooks/verify-time.sh`)
  - 경고는 검증 결과를 바꾸지 않는다 → 통과·실패는 검증 명령이 정한다
  - 건너뛰기(검증 명령을 돌리지 않음)는 기록하지 않는다
- `FR#7` [요구사항] 절차가 검증 시간을 다룬다.
  - `/adk:verify`: FR#6 경고가 나오면 파일별 시간을 재어 원인을 찾고, 고치거나 늘어난 근거를 PR 본문에 적는다
  - `/adk:tdd`: Refactor 에서 새 테스트의 실행 시간을 보고, 외부 호출·대기·반복 프로세스 생성으로 느린 것을 줄인다
  - 템플릿·adk `CLAUDE.md` 원칙: "CI 는 PR 에서 항상 전체를 돌리고, 같은 트리를 이미 통과한 push·태그는 그 결과를 쓴다"
  - adk `CLAUDE.md` 배포 절: version 은 배포 묶음의 마지막 PR 에 싣는다 → version 만 올리는 PR 을 따로 만들지 않는다
- `FR#8` [요구사항] 커밋·merge 게이트는 merge·commit 판정 대상이 아닌 명령에서 외부 명령을 명령 해석기(awk) 한 번만 부른다.

  ```
  Given 게이트가 PATH 에 awk 만 있는 환경에서 돈다
  When  판정 대상이 아닌 명령(`ls`, `git status`, `gh pr view 12`)을 받는다
  Then  awk 를 한 번 부르고 통과하며, 판정 결과는 PATH 제한이 없을 때와 같다
  ```

  - 판정 대상 명령(`git commit`·`git config`·`gh pr merge` 등)과 막는 경로는 지금처럼 필요한 외부 명령을 쓴다 → 판정 규칙은 바꾸지 않는다
  - 판정 결과는 기존 테스트(`tests/commit-gate.test.sh`·`tests/merge-gate.test.sh`)와 mutation 목록이 그대로 고정한다
- `FR#9` [요구사항] 템플릿·adk `verify.sh` 는 지금 작업 트리가 마지막 전체 통과 트리와 같으면 검증 명령을 건너뛰고 통과를 기록한다. `--full` 이면 같은 트리여도 전체를 돈다.

  ```
  Given 마지막 전체 통과 기록이 있고 지금 작업 트리(미추적 포함)가 그 트리와 같다
  When  sh .claude/hooks/verify.sh
  Then  검증 명령을 실행하지 않고, 같은 트리라는 사실과 --full 안내를 출력하고, 통과를 기록한다
  ```

  - 기록이 없거나(새 워크트리 포함) 트리를 구하지 못하면 전체를 돈다 (NFR#1)
  - `--full`·`--check` 밖의 인자는 종료 코드 2 로 거부한다 → 오타 인자가 건너뛰기로 통과하지 않는다
  - 전체 실행이 실패하면 기록을 지운다 → 실패한 `--full` 뒤 같은 트리가 건너뛰기로 통과하지 않는다
  - 의존성·도구를 바꿨지만 트리가 같은 경우는 `--full` 로 다시 돈다
- `FR#10` [요구사항] 로컬 리뷰·스펙 대조 agent 는 검증 명령과 테스트를 실행하지 않는다.
  - 읽기 전용 hook 허용 목록에서 `sh tests/*.test.sh`·`sh .claude/hooks/verify.sh` 를 뺀다 → 두 agent 의 모든 `sh` 실행을 막는다
  - 검증 결과는 부르는 쪽이 작업 메시지에 넣는다: `verify.sh --check` 로 확인한 "리뷰할 HEAD 트리 = 마지막 통과 트리" 여부. Dependabot PR 리뷰(`/adk:deps` 3)는 그 PR 의 CI 결과
  - 실행해야 확인할 수 있는 의심은 (추정)과 실패 시나리오로 남긴다 → 작성 세션이 테스트로 확인한다
- `FR#11` [요구사항] 로컬 리뷰·스펙 대조가 도는 동안 세션은 그 워크트리를 바꾸지 않는다 → agent 가 읽는 파일과 리뷰할 HEAD 가 어긋나지 않는다. 고칠 것은 agent 가 끝난 뒤 반영한다.
- `NFR#1` [요구사항] 건너뛰기는 모두 fail-closed 다. 판정 입력을 얻지 못하면 건너뛰지 않는다.
- `NFR#2` [요구사항] 건너뛰기 조건(FR#1·FR#3)은 검증의 통과 경로다 → 조건마다 `tests/mutations.tsv` 행을 둔다.
- `NFR#3` [요구사항] 필수 check 이름(`test`, 템플릿 `verify`)은 그대로 둔다 → ruleset 을 바꾸지 않는다.

## 6. 동작 로직 및 정책

### 흐름

```mermaid
flowchart TB
  subgraph AS-IS
    direction LR
    A1[PR CI 전체] --> A2[merge] --> A3[push CI 전체] --> A4[tag] --> A5[release 검증 명령]
  end
  subgraph TO-BE
    direction LR
    B1[PR CI 전체] --> B2[merge] --> B3[push: 트리 같음 → 재사용] --> B4[tag] --> B5[release: 재사용]
  end
  AS-IS ~~~ TO-BE
```

| D | 결정 | 기각한 대안 | 근거 |
| --- | --- | --- | --- |
| D1 | 재사용 판정은 트리 해시 일치 + 같은 이름 check 성공 [FR#1] (소유자 승인 2026-12-08 "권장대로") | 커밋 SHA 일치, PR 번호만 확인 | squash merge 는 새 커밋을 만든다 → SHA 는 다르고 트리는 같다. 사이에 다른 merge 가 끼면 트리가 달라져 전체를 돈다 |
| D2 | check 는 GitHub Actions 앱이 만든 것만 센다 [FR#1] | 이름만 비교 | 다른 앱·API 로 같은 이름의 check 를 만들 수 있다. PR 이 workflow 를 바꿔 check 를 통과시키는 경로는 지금도 필수 check 가 같은 결과를 믿으므로 새 구멍이 아니다 |
| D3 | mutation 건너뛰기는 고정 경로 목록 [FR#3] | 행마다 테스트가 읽는 파일 추적 | 테스트가 읽는 파일을 기계로 알 수 없다. 문서·version 만 바꾼 PR 이 측정한 낭비의 대부분이다 |
| D4 | 러너 4개 × 작업자 CPU 수, fail-fast [FR#4] | 러너 수만 늘림 | 잡힌 행이 첫 실패 뒤에도 파일 전체를 도는 시간이 행 시간의 대부분이다. 러너 분할은 public 저장소라 비용이 없다 |
| D5 | 경고 기준 1.5배 + 30초 [FR#6] | 절대 시간 상한 | 저장소마다 정상 시간이 다르다. 30초 미만의 변동은 PC 부하로도 난다 |
| D6 | 같은 트리는 건너뛰고 다시 돌릴 때는 `--full` [FR#9] (소유자 지시 2026-12-08 "이번 PR 에 다 고치세요") | 같은 트리도 전체 실행(spec_verify-skip D5) | 세션 기록 집계: 이미 통과한 같은 트리 재실행 388회·200분. 같은 트리를 다시 돌리려는 경우(의존성 갱신)는 드물고 명시할 수 있다 |
| D7 | 리뷰·스펙 대조는 실행하지 않고 통과 기록을 받는다 [FR#10] | 리뷰어가 의심 확인용으로 테스트 실행 | 세션 기록 집계: 리뷰 277회 중 테스트 재실행 156분, 스펙 대조 59회 중 32분. 같은 트리의 통과는 이미 기록돼 새 정보가 없고, 워크트리가 바뀌는 중이면 리뷰 HEAD 와 다른 결과를 낸다 |
| D8 | 리뷰 중 워크트리 고정은 절차 규칙 [FR#11] | 리뷰용 사본 워크트리 | 사본을 만들면 의존성 설치·빌드가 다시 필요한 저장소가 있다. 리뷰가 실행을 하지 않으면(FR#10) 읽기 대상만 고정하면 된다 |

## 7. 테스트 및 검증 기준

| TC | 대상 | Then | 비고 |
| --- | --- | --- | --- |
| TC#143 | FR#1 NFR#1 NFR#2 | 가짜 gh: merge 된 PR head 트리 같음 + Actions check 성공 → `run=false` 와 그 head 를 적은 notice. 자신의 check 성공 → `run=false`. 트리 다름·check 실패·진행 중·없음·다른 앱·같은 이름 중 하나 실패·조회 오류·PR 이벤트 → `run=true` | `tests/ci-reuse.test.sh` |
| TC#144 | FR#1 FR#2 NFR#1 NFR#2 NFR#3 | adk `test.yml`: 검사 job 은 `reuse` 출력이 `false` 일 때만 건너뜀. `test` 집계 step 을 실행: push + `run=false` 의 건너뜀만 통과, PR 이벤트·`run` 이 `true`·빈 값·실패·취소 → 실패. 템플릿 `ci.yml`·`release.yml`: 검증 step 이 재사용 출력이 `false` 일 때만 건너뜀, 배포 step 은 조건 없음. job 이름 `test`·`verify` 유지 | `tests/ci-reuse.test.sh` |
| TC#156 | FR#1 | adk `test.yml`: `reuse` 출력으로 건너뛸 수 있는 job 의 아래(전이) job 은 `if` 에 `always()`·`!cancelled()` 가 있음. `tag` 는 push·`!cancelled()`·`needs.test.result == 'success'` 조건 | `tests/ci-reuse.test.sh` |
| TC#145 | FR#3 NFR#1 NFR#2 | 바뀐 파일이 `docs/`·루트 `README.md`·`CLAUDE.md`·`plugin.json` 뿐 → 종료 코드 1(불필요). 다른 파일 하나라도 → 0. 바뀐 파일 없음·base 없음 → 0 | `tests/mutation.test.sh` |
| TC#146 | FR#4 | `MUTATION_SHARD` 0/2·1/2 의 행 합집합이 전체이고 겹치지 않음, 형식 오류(`2/2`·`x`·`1`·`0/0`·`-1/2`) → 종료 코드 2. 테스트에 `ADK_FAIL_FAST=1` 이 전달되고 `MUTATION_SHARD` 는 전달되지 않음 | `tests/mutation.test.sh` |
| TC#147 | FR#4 | `tests/mutations.tsv` 가 가리키는 테스트 파일마다 `ADK_FAIL_FAST` 가 있으면 첫 실패에서 끝남: 실패 기록 지점이 모두 fail-fast 함수를 거침 | `tests/mutation.test.sh` |
| TC#148 | FR#5 NFR#1 | `run-all.sh`: 모두 통과 → 0, 하나 실패 → 1 과 그 파일 이름, 파일 없음 → 실패, 출력이 파일별로 묶임, 작업자 3이면 세 파일이 동시에 실행 중인 시점이 있음(실행 시간이 아니라 실행 중 표지로 판정) | `tests/run-all.test.sh` |
| TC#153 | FR#9 NFR#1 NFR#2 | 렌더 저장소: 전체 통과 뒤 바뀐 것 없이 `verify.sh` → 검증 명령 미실행·같은 트리 출력·`--check` 통과. `--full` → 검증 명령 실행. 알 수 없는 인자 → 2, 미실행. `--full` 실패 뒤 같은 트리 → 실행. 미추적 파일 하나 추가 → 실행. 기록 없음 → 실행 | `tests/verify.test.sh` |
| TC#154 | FR#10 | 읽기 전용 hook: `adk:reviewer`·`adk:spec-verifier` 의 `sh tests/x.test.sh`·`sh .claude/hooks/verify.sh`·`sh .claude/hooks/verify.sh --check` → 막힘. `adk:reviewer`·`adk:spec-verifier` 정의, `review.md` 에 테스트·검증 실행 허용 문구 없음, 통과 기록을 받는다는 문구 있음 | `tests/readonly-agent.test.sh`, `tests/review-prompt.test.sh` |
| TC#155 | FR#10 FR#11 | `/adk:ship` 1-1·`/adk:verify` 2·`/adk:deps` 3(CI 결과) 이 작업 메시지에 통과 기록을 넣는다는 문구, `/adk:ship` 1-1·`/adk:verify` 2 에 agent 가 도는 동안 워크트리를 바꾸지 않는다는 문구 존재 | `tests/review-prompt.test.sh` |
| TC#149 | FR#6 | `verify-time.sh`: 100→151·10→40 경고, 100→150(1.5배 이하)·10→39(30초 미만)·직전 없음·숫자 아님 → 경고 없음. 렌더 저장소 `verify.sh` 전체 통과 뒤 공통 git 디렉터리에 시간 기록, 건너뛰기는 기록하지 않음 | `tests/verify.test.sh` |
| TC#152 | FR#8 | PATH 에 awk 기록 wrapper 만 둔 환경: 커밋·merge 게이트가 `ls -la`·`git status`·`gh pr view 12`·`echo merge` 에서 종료 코드 0, awk 호출 1회. `git commit -n`·`gh pr merge 12 --admin` 은 여전히 종료 코드 2 | `tests/hook-cost.test.sh` |
| TC#150 | FR#7 | 템플릿·adk `CLAUDE.md` 원칙 문구, adk 배포 절의 version 규칙, `/adk:verify`·`/adk:tdd` 의 시간 규칙 존재 | (수동) 대조 |
| TC#151 | US#1 | 이 변경 뒤 adk version PR 의 CI 와 merge → tag 시간 | (수동) PR run·main push run 관측 |

## 부록 — 변경 이력

- GH-134: 재사용 push 에서 `tag` job 이 건너뛰지 않게 상태 함수 명시
- GH-132: 같은 트리 재검증 제거(CI·로컬), mutation 범위·분할·fail-fast, 테스트 병렬, 검증 시간 신호, 게이트 hook 보조 프로세스 제거, 리뷰·스펙 대조의 테스트 재실행 제거
