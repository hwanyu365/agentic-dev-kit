# agentic-dev-kit — init 인터뷰 기본값

## 1. 개요

- 문서 정보: 작성 2026-11-30 / 기준 커밋 `0aa876d` (origin/main) / 이슈 GH#93, GH#105
- 기능: `/adk:init` 인터뷰가 자리표시자마다 제안하는 기본값을 정하고, 저장소가 고르는 값(개발 브랜치·머지 방식)을 템플릿·스킬이 읽게 한다
- 목적 (Why)
  - 테스트 위치 기본값이 소스 옆이고 사용자 전역 규칙을 우선한다 → 테스트를 소스와 분리해 두려는 저장소도 매번 기본값을 고쳐 답해야 한다.
  - 개발 브랜치가 `main`, merge 방식이 squash 로 템플릿·스킬에 고정돼 있다 → 다르게 정한 저장소는 `--update` 마다 렌더 결과를 손으로 고치고, 스킬 절차가 저장소 규칙과 어긋나 멈춘다 (개발 브랜치 `develop`·버전 브랜치, 독립 PR 을 rebase 로 merge 하는 저장소).

## 2. 목표 및 범위

- In Scope: init 질문 표의 `{{TEST_LOCATION}}` 기본값, 자리표시자 `{{BASE_BRANCH}}`·`{{MERGE_METHOD}}` 와 그 값을 읽는 템플릿·스킬
- Out of Scope
  - 이미 적용된 저장소의 테스트 위치 → `--update` 는 `CLAUDE.md` 에 남은 값을 읽으므로 바뀌지 않는다
  - adk 저장소 자신의 테스트 위치 → `tests/` 에 둔 이유가 `CLAUDE.md` 개발 절차에 있다

## 3. 요구사항

- `US#1` [요구사항] 저장소 소유자로서, 테스트를 소스와 분리해 관리하기 위해, init 이 별도 `test/` 폴더를 테스트 위치 기본값으로 제안하기를 원한다. → FR#1
- `FR#1` [요구사항] init 은 `{{TEST_LOCATION}}` 의 기본값으로 `test/` 아래 소스 경로 미러를 제안한다 (저장소 소유자 결정 2026-11-30).

  ```
  Given 기존 코드에 테스트 위치가 없고 스택이 경로를 강제하지 않는 저장소
  When  /adk:init 인터뷰가 {{TEST_LOCATION}} 을 묻는다
  Then  기본값으로 test/{소스 경로}/{file}.test.* 를 제안한다 (src/a/b.ts → test/a/b.test.ts)
  ```

  - 실패 경로: 기존 코드에 테스트 위치가 있으면 그 값, 스택이 경로를 강제하면 그 경로와 이유를 기본값으로 쓴다.
  - 사용자 전역 규칙의 테스트 위치는 기본값을 바꾸지 않는다.
- `US#2` [요구사항] 저장소 소유자로서, 개발 브랜치와 merge 방식을 저장소 규칙대로 두기 위해, init 에서 고른 값을 템플릿·스킬이 따르기를 원한다. → FR#2, FR#3, FR#4
- `FR#2` [요구사항] init 은 `{{BASE_BRANCH}}`(개발 브랜치)를 묻고 기본값으로 원격 기본 브랜치(`gh repo view --json defaultBranchRef`)를 제안한다.

  ```
  Given 원격 기본 브랜치가 develop 인 저장소
  When  /adk:init 이 BASE_BRANCH=develop 으로 렌더한다
  Then  CLAUDE.md GIT 절에 "- 개발 브랜치: `develop`", ci.yml push 대상 develop, verify.sh 추적성 기준 origin/develop, 브랜치 보호 줄이 develop 이다
  ```

- `FR#3` [요구사항] init 은 `{{MERGE_METHOD}}`(`squash`·`rebase`·`merge`)를 묻고 기본값으로 `squash` 를 제안한다. 자율 범위가 `merge` 면 묻지 않고 `squash` 다.

  ```
  Given 자율 범위 pr 이고 리뷰 반영을 amend 로 하는 저장소
  When  /adk:init 이 MERGE_METHOD=rebase 로 렌더한다
  Then  CLAUDE.md GIT 절에 "- 머지 방식: `rebase`", settings.json allow 가 gh pr merge --rebase 다
  ```

  - 실패 경로: 세 값 밖의 답은 받지 않고 다시 묻는다 → merge 게이트가 그 밖의 값을 막는다 (merge 게이트 스펙 FR#12)
- `FR#4` [요구사항] 스킬은 개발 브랜치·merge 방식을 저장소 `CLAUDE.md` GIT 절의 "개발 브랜치"·"머지 방식" 줄에서 읽고, 줄이 없으면 `main`·`squash` 로 본다. 스킬 안에 `origin/main`·`branches/main`·`--squash` 를 고정해 쓰지 않는다.

## 6. 동작 로직 및 정책

| D | 결정 | 기각한 대안 | 근거 |
| --- | --- | --- | --- |
| D1 | `test/` 아래 소스 경로 미러 [FR#1] (저장소 소유자 결정 2026-11-30) | `tests/` 미러, `test/` 평평하게, 소스 옆 | 미러는 소스 경로로 대응 테스트를 바로 찾고 같은 파일 이름이 충돌하지 않는다 |
| D2 | 사용자 전역 규칙을 기본값에 반영하지 않음 [FR#1] (저장소 소유자 결정 2026-11-30) | 전역 규칙이 있으면 그것을 기본값으로 | 전역 규칙이 있으면 기본값이 바뀌어, 틀의 기본값이 사용자 환경마다 달라진다 |
| D3 | 개발 브랜치·merge 방식을 자리표시자로 렌더하고 `CLAUDE.md` 에 한 줄씩 둔다 [FR#2 FR#3 FR#4] (자동 실행 권장안 2026-12-07) | 스킬마다 `gh repo view` 로 조회 | 원격 기본 브랜치가 개발 브랜치가 아닌 저장소(버전 브랜치가 기본)가 있다. `ci.yml` 은 실행 중에 조회할 수 없다 |
| D4 | 자율 범위 `merge` 는 squash 고정 [FR#3] (자동 실행 권장안 2026-12-07) | 모든 자율 범위에서 선택 | `merge` 의 리뷰 반영은 새 커밋이라 rebase·merge commit 이면 반영 커밋이 그대로 쌓인다 |

## 7. 테스트 및 검증 기준

| TC | 대상 | Then | 비고 |
| --- | --- | --- | --- |
| TC#117 | FR#1 | init 질문 표의 `{{TEST_LOCATION}}` 기본값이 `test/` 소스 경로 미러이고, 기존 코드의 위치·스택 강제 경로가 우선하며, 사용자 전역 규칙을 적지 않음 | (수동) 대조 |
| TC#131 | FR#2 FR#3 | 고정 렌더(`BASE_BRANCH=develop`, `MERGE_METHOD=rebase`)의 `CLAUDE.md` 개발 브랜치·머지 방식 줄, `ci.yml` push 대상, `verify.sh` 추적성 기준, `settings.json` merge allow 가 고른 값이고 템플릿에 `origin/main`·`branches: [main]`·`--squash:*` 가 없음 | `tests/render.test.sh` |
| TC#132 | FR#4 | 스킬(`plugins/adk/skills/`)에 `origin/main`·`branches/main`·`gh pr merge`·`gh stack merge` 의 `--squash` 가 없음 | `tests/render.test.sh` |

## 부록 — 변경 이력

- GH-93: init 의 테스트 위치 기본값을 `test/` 소스 경로 미러로 변경
- GH-105: 자리표시자 `{{BASE_BRANCH}}`·`{{MERGE_METHOD}}`, 스킬이 `CLAUDE.md` 의 두 값을 읽음
