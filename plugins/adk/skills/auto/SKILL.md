---
name: auto
description: 저장소 소유자가 자리를 비우는 동안 백로그와 검토로 찾은 개선·신규 기능을 묻지 않고 spec → ship 으로 반복 처리하는 완전 자동화 실행을 시작·종료한다. 소유자가 /adk:auto 시작 또는 종료를 지시했을 때 쓴다.
argument-hint: "시작 [지시] | 종료 | 상태"
disable-model-invocation: true
---

# /adk:auto

실행 상태는 main 클론의 `.adk/auto-owner`(소유자 입력 증명)와 `.adk/auto`(진행 상태)다 → 둘 다 있고 `.adk/auto` 에 `end=` 줄이 없으면 실행 중이다. 주기 절차는 [cycle.md](cycle.md) 이고, 실행 중에는 플러그인 Stop hook 이 턴 종료를 막고 그 파일을 가리킨다.
main 클론 경로: `$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")`

## 0. 전제

- `CLAUDE.md` 에 `## 자율 범위` 절이 없으면 ADK 저장소가 아니다. 진행하지 않고 알린다.
- 세션 위치에서 `git rev-parse --show-prefix` 가 성공하고 출력이 비어 있고, 그 위치가 main 클론이어야 한다 → 아니면 시작하지 않고 알린다 (CLAUDE.md 원칙 "세션은 저장소 최상위에서 연다").
- 자율 범위는 `pr`·`merge` 모두 된다. 이슈마다 마지막 단계가 그 값대로다.
- 시작할 때 main 클론 `.adk/auto-owner` 가 없으면 시작하지 않고, 소유자에게 `/adk:auto 시작` 을 직접 입력하라고 알린다.
  - 그 파일은 플러그인 UserPromptSubmit hook 이 소유자가 입력한 원문 `/adk:auto 시작` 에만 만든다 → 세션은 시작 증명을 만들 수 없다. 템플릿 deny `Edit(//**/.adk/auto-owner)` 가 세션의 쓰기를 막는다.
    - `시작` 뒤에 공백·문장부호로 나눠 지시를 덧붙여도 된다 (`/adk:auto 시작. 기획부터`). `시작해` 처럼 글자가 바로 붙으면 시작이 아니다.
  - `/adk:auto 종료` 원문은 hook 이 그 파일을 지운다 → 그 뒤 Stop hook 은 이어 가지 않는다. 덧붙임 규칙은 시작과 같다.

## 1. 시작

- `.adk/auto` 가 이미 있으면 새로 시작하지 않고 3 의 상태를 보여 준다. `end=` 가 있는 지난 실행의 기록은 시작 입력 때 hook 이 지운다.
- 검토 입력을 정한다 → 백로그가 비었을 때 검토가 저장소 밖까지 본다 ([cycle.md](cycle.md) "2. 검토").
  - `source`: 대상 플랫폼·도메인의 매뉴얼·API 문서·업데이트 기록 URL 또는 경로
  - `run`: 대상 SW 를 로컬·시험 환경에서 실행해 기능을 구동하는 명령과 관측 방법(로그 위치 등)
    - 시험 전용 상태(치트·전부 해금 등)로 실행한다면 그 사실과 깨끗한 상태에서 첫 사용부터 돌리는 방법을 함께 적는다 → 검토가 새 사용자 흐름을 돌린다 ([cycle.md](cycle.md) "2. 검토").
  - CLAUDE.md·README·지난 실행 기록 이슈에서 찾고, 없으면 소유자에게 묻는다. 없다고 하면 비워 둔다.
- `시작` 뒤에 덧붙인 지시(시작 지점·검토 방향 등)는 소유자 지시로 받아 실행 방향으로 쓰고, 기록 이슈 본문에 남긴다 → 세션 문맥이 압축돼도 다음 주기가 읽는다.
- 허용 규칙: 아래 기본 목록에 이 저장소의 값(절대 경로, owner/repo, 개발 브랜치 → `CLAUDE.md` GIT 절, 없으면 `main`)을 채워 보여 주고 승인받는다. 승인한 것만 main 클론 `.claude/settings.local.json` 의 `permissions.allow`·`permissions.additionalDirectories` 에 더한다. 이미 있는 항목은 더하지 않는다.
  - dontAsk 에서는 허용 규칙 밖 호출이 묻지 않고 거부된다 → 파일 편집도 규칙이 있어야 한다. auto 에서는 규칙 밖 호출을 분류기가 판단한다 → 규칙에 있는 호출은 분류기 없이 바로 실행된다.
  - 워크트리 `../{project}-GH-{번호}` 는 작업 디렉터리 밖이다 → 상위 폴더를 `additionalDirectories` 에 두고 편집은 워크트리 이름 패턴으로만 허용한다.
  - 경로 규칙은 파일시스템 절대 경로를 `//` 로 시작하고, Windows 경로는 `/e/01_dev` 같은 POSIX 형태로 쓴다.
  - 쓰기가 가능한 범용 명령(`gh api` 일반, `curl`, `sh -c`, 스크립트 실행기)은 넣지 않는다 → 커밋·merge 게이트 밖 경로가 열린다. 그런 명령이 필요한 단계는 거부되면 건너뛴다 (cycle.md "건너뛰기").
  - 막지 못하는 범위도 승인 때 함께 보인다: Bash 규칙의 `*` 는 공백도 맞는다 → `git push … <작업 브랜치> <다른 ref>`·`git push origin v1 :main` 처럼 작업 브랜치·`v*` 규칙 뒤에 인자를 더한 push 는 통과한다. 브랜치 보호(PR 로만 merge, force push 금지)가 있으면 그것이 최종 경계이고, 없으면 이 규칙이 유일한 경계다. auto 모드로 돌리면 규칙 밖 호출도 분류기가 허용하면 실행된다 → 경계는 규칙·분류기·deny·커밋·merge 게이트다.

  | 규칙 | 쓰는 곳 |
  | --- | --- |
  | `additionalDirectories`: `<main 클론 상위 절대 경로>` | 워크트리 접근 |
  | `Read(//<이 스킬 폴더의 상위 skills 폴더 POSIX 경로, 버전 폴더는 *>/**)` | Stop hook 이 가리키는 `cycle.md` 와 그 안에서 읽는 다른 스킬 → 플러그인 폴더는 작업 디렉터리 밖이라 규칙 없이는 거부된다. 설치 경로의 버전 폴더(`…/adk/0.27.0/skills`)는 `*` 로 쓴다 → 플러그인을 갱신해도 규칙이 맞는다 |
  | `Edit(//<main 클론 POSIX 경로>/.adk/**)` | `.adk/auto`·handoff 갱신 → `/` 하나로 시작하는 규칙은 설정 파일 위치 기준이라 `.claude/` 안에 두면 `.claude/.adk` 를 가리킨다. `.adk/auto-owner` 는 deny 가 먼저 막는다 |
  | `Edit(//<상위 POSIX 경로>/<project>-GH-*/**)` | 워크트리 안 편집 |
  | `Bash(git fetch:*)`, `Bash(git pull --ff-only:*)` | 동기화 |
  | `Bash(sh .github/spec-trace.sh:*)` | `/adk:spec` 4 의 추적성 점검 |
  | `Bash(git push -u origin */GH-*)`, `Bash(git push origin */GH-*)`, `Bash(git push --force-with-lease origin */GH-*)`, `Bash(git push origin --delete */GH-*)`, `Bash(git branch -d */GH-*)`, `Bash(git branch -D */GH-*)` | 작업 브랜치 push·정리 (CLAUDE.md GIT 절의 브랜치 이름) |
  | `Bash(gh issue create:*)`, `Bash(gh issue comment:*)`, `Bash(gh issue edit:*)`, `Bash(gh issue close:*)`, `Bash(gh label create:*)` | 이슈·기록·라벨 |
  | `Bash(gh pr edit:*)`, `Bash(gh run watch:*)`, `Bash(gh run rerun:*)` | PR 본문 갱신·CI 대기 |
  | `Bash(gh api repos/<owner>/<repo>/branches/<base>/protection)`, `Bash(gh api repos/<owner>/<repo>/rules/branches/<base>)` | ship 3-5 조회 (인자 없는 정확 일치) |
  | `Bash(git tag v*)`, `Bash(git push origin v*)`, `Bash(gh release edit:*)` | 종료 때 배포 (CLAUDE.md 에 배포 절이 없을 때만) |
  | `WebFetch(domain:<source 의 도메인>)`, `run` 의 명령 | 검토의 외부 자료 읽기·대상 실행 |

- 소유자가 허용 규칙을 승인하지 않아 시작을 그만두면 main 클론 `.adk/auto` 에 `end=cancel` 한 줄만 쓰고 끝낸다 → Stop hook 이 `.adk/auto-owner` 를 지운다.
- 라벨 `auto-run`·`auto`·`needs-owner`·`deferred` 가 없으면 만든다.
- 실행 기록 이슈를 만든다: 제목 `완전 자동화 실행 {YYYY-MM-DD}`, 라벨 `auto-run`, 본문에 시작 시각·자율 범위·더한 규칙·종료 조건(처리할 열린 이슈가 없고 근거를 남긴 검토 후 진행할 항목 없음, 또는 소유자 종료 지시).
- main 클론 `.adk/auto` 를 쓴다. 한 줄에 `키=값` 하나다.

  ```
  done=0
  issue=<기록 이슈 번호>
  started=<YYYY-MM-DD HH:mm>
  source=<검토 자료 하나>    # 자료마다 한 줄, 없으면 줄 없음
  run=<대상 실행 방법>
  rule=<더한 규칙 하나>      # 더한 규칙마다 한 줄
  dir=<더한 additionalDirectories 하나>
  ```

- 소유자에게 안내하고 이 턴을 끝낸다.
  - 권한 모드를 `dontAsk`(CLI) 또는 `auto`(데스크톱 앱 포함)로 둔 뒤 `계속` 을 입력하면 실행이 시작된다. 데스크톱 앱에는 `dontAsk` 가 없다. 다른 모드에서는 Stop hook 이 이어 가지 않는다 → 승인 프롬프트에서 멈추지 않게 한다. `bypassPermissions`(권한 무시)로 열린 세션도 `auto` 로 낮춘다 → deny 밖 모든 호출을 허용하는 모드에서는 이어 가지 않는다.
  - 멈추려면 `/adk:auto 종료`. 진행 중인 단계를 정리한 뒤 멈춘다.
- 다음 턴부터 [cycle.md](cycle.md) 를 따른다.

## 2. 종료

- 소유자가 지시하면 [cycle.md](cycle.md) "4. 종료" 를 수행한다.
- `.adk/auto` 의 `rule`·`dir` 줄에 적힌 항목만 settings.local.json 에서 지운다. 원래 있던 항목은 남긴다.
  - `.claude` 는 보호 경로라 dontAsk·auto 에서는 쓰기가 거부될 수 있다 → 거부되면 지울 항목을 보고에 적고 소유자가 지운다. `.adk/auto` 의 `end=` 는 적는다.

## 막지 못하는 범위

- 시작 증명: Claude Code 가 분석하지 못하는 쓰기(`python -c`·스크립트 파일 안의 쓰기)와 세션 밖 사람·프로세스가 만든 `.adk/auto-owner` 는 막지 못한다.
- 종료: 세션이 `end=` 를 사실과 다르게 쓰는 것, `rm` 등으로 `.adk/auto-owner` 를 지우는 것은 막지 못한다 → Edit deny 가 `rm` 을 검사하는지는 공식 문서로 확정되지 않았다. 종료는 기록 이슈의 요약 코멘트로 확인한다.
- Stop hook 이 돌지 않는 종료(사용자 중단·API 오류·한도·앱 종료)와 도구 호출 없는 연속 block 8회 상한(`CLAUDE_CODE_STOP_HOOK_BLOCK_CAP`)에서는 이어 가지 않는다.
  - 도구를 부르면 상한을 처음부터 다시 센다 → 진행할 수 없는 상태를 이어 갈 때마다 도구로 다시 확인하는 세션은 이 상한으로 끝나지 않는다. `/adk:auto 종료` 로 멈춘다.

## 3. 상태

- `.adk/auto` 의 `done`·`started`·기록 이슈 링크, 진행 중인 이슈·브랜치·PR, `needs-owner` 로 건너뛴 이슈를 조회해 결론부터 보고한다.
