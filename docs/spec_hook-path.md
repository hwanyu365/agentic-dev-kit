# agentic-dev-kit — git hook 경로 설정과 테스트의 git 설정 격리

## 1. 개요

- 문서 정보: 작성 2026-12-07 / 기준 커밋 `074af14` (origin/main) / 이슈 GH#113
- 기능: 템플릿 `.claude/hooks/hooks-path.sh` 가 hook 경로를 맞추거나 막을 때의 안내, adk 테스트가 사용자 git 설정과 격리되어 도는 것
- 목적 (Why)
  - `git config --get` 은 로컬·전역·시스템 중 적용되는 값을 돌려준다 → 전역에만 `core.hooksPath` 가 있는 PC 에서는 "되돌린다" 안내가 무엇을 되돌릴지 알려 주지 않는다
    - 로컬에 `.githooks` 를 두면 그 저장소에서 전역 hook 이 꺼진다 → 사람이 알고 정해야 한다
  - adk 테스트가 사용자 전역 설정을 읽으면 그 PC 의 hook 경로·alias·서명 설정이 시험 저장소의 판정을 바꾼다 → 같은 코드가 PC 마다 다르게 통과·실패한다

## 2. 목표 및 범위

- In Scope
  - `hooks-path.sh` 가 hook 경로를 바꾸지 않고 실패할 때 값의 출처(로컬 / 전역·시스템)를 구분한 안내
  - `tests/*.test.sh` 의 git 설정 격리
- Out of Scope
  - 차단 여부: 적용되는 hook 경로가 `.githooks` 가 아니면 지금처럼 실패한다 → pre-commit 이 돌지 않는 클론에서 커밋이 조용히 통과하지 않는다
  - 사람이 터미널·IDE 에서 한 커밋을 pre-commit 검사에서 빼는 것 (GH#113 항목 2) → 차단 장치에 "이 형태는 검사하지 않는다" 예외를 넣는 변경이라 CLAUDE.md 원칙(허용 목록)과 충돌한다 → 저장소 소유자 결정 대기 (GH#117)
  - `tests/runtime.sh` → CI 러너에서 시험 저장소를 다루는 관문 스크립트이고 `tests/*.test.sh` 가 아니다

## 3. 요구사항

- `FR#1` [요구사항] 적용되는 `core.hooksPath` 가 `.githooks` 가 아니고 로컬 값이 비어 있으면(전역·시스템 값), `hooks-path.sh` 는 설정을 바꾸지 않고 실패하며 안내에 `git config --local core.hooksPath .githooks` 와 그 저장소에서 기존 hook 이 꺼진다는 것을 적는다.

  ```
  Given 로컬 core.hooksPath 가 없고 전역 값이 /elsewhere 인 클론
  When  세션 시작 hook 으로 hooks-path.sh 를 실행한다
  Then  종료 코드 2, 로컬 값은 여전히 비어 있고, 안내에 --local 설정 명령과 전역 hook 이 꺼진다는 문구가 있다
  ```

  - 로컬 값이 `.githooks` 밖이면 지금 안내(사람이 되돌린다)를 그대로 쓴다
- `FR#2` [요구사항] `tests/*.test.sh` 는 모두 `tests/git-env.sh` 를 읽어 사용자 전역·시스템 git 설정과 환경변수 설정(`GIT_CONFIG_COUNT`·`GIT_CONFIG_PARAMETERS`)을 쓰지 않는다.
  - 커밋 작성자는 환경변수로 준다 → 전역 `user.*` 없이도 커밋이 된다
  - 전역 설정 파일을 쓰지 않는다 → 격리가 빠져도 사용자 설정을 바꾸지 않는다

## 6. 동작 로직 및 정책

| D | 결정 | 기각한 대안 | 근거 |
| --- | --- | --- | --- |
| D1 | 전역·시스템 값만 있으면 로컬을 덮지 않고 실패 [FR#1] (자동 실행 권장안 2026-12-07) | 로컬에 `.githooks` 를 자동 설정 | 전역 hook(사내 검사 등)이 그 저장소에서 조용히 꺼진다 → 기존 `.git/hooks` 가 있을 때와 같이 사람이 정한다 |
| D2 | 격리는 모든 `tests/*.test.sh` 에 [FR#2] (자동 실행 권장안 2026-12-07) | hook 경로를 쓰는 테스트에만 | 전역 alias·서명·hook 경로는 커밋을 만드는 모든 테스트에 닿는다 → 대상을 고르면 새 테스트에서 빠진다. 허용 목록처럼 전체를 요구하고 TC 가 빠진 파일을 찾는다 |

## 7. 테스트 및 검증 기준

| TC | 대상 | Then | 비고 |
| --- | --- | --- | --- |
| TC#137 | FR#1 | 전역에만 `/elsewhere` 인 클론에서 `hooks-path.sh` 종료 코드 2, 로컬 값 비어 있음, 안내에 `--local` 설정 명령·"꺼진다", `--check` 도 2 | `tests/pre-commit.test.sh` |
| TC#138 | FR#2 | `tests/*.test.sh` 마다 `git-env.sh` 를 읽음, 바깥 전역 설정·`GIT_CONFIG_PARAMETERS` 에 hook 경로가 있어도 격리 뒤 시험 저장소의 hook 경로가 비어 있음 | `tests/git-env.test.sh` |

## 부록 — 변경 이력

- GH-113: 전역 hook 경로 안내, 테스트의 git 설정 격리
