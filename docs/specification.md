# agentic-dev-kit 스펙

- **프로젝트:** Claude Code agent 가 SDD + TDD 로 개발하게 하는 프로젝트 틀과 절차 스킬
- **작성 규칙:** `plugins/adk/template/docs/rules_spec.md` → 틀이 적용 저장소에 내보내는 원본을 adk 도 그대로 따른다
- **TC 번호:** 기능 파일과 무관하게 저장소 전체에서 이어 붙인다 → 추적성 검사가 번호 하나를 한 정의로 본다

## 작업 기준 색인

| 작업 | 스펙 위치 |
| --- | --- |
| 커밋 게이트가 막는 `git commit` 형태·명령 해석기를 고친다 | `spec_commit-gate.md` §3·§6 |
| merge 게이트의 `gh pr merge`·`gh stack merge` 판정을 고친다 | `spec_merge-gate.md` §3 |
| Dependabot PR 의 리뷰·merge 판정(`/adk:deps`, merge 게이트)을 고친다 | `spec_dependabot-merge.md` §3·§6 |
| PR 리뷰·ready·merge 흐름(`/adk:ship`·`/adk:watch`, 리뷰 워크플로)을 고친다 | `spec_review-flow.md` §3·§6 |
| 배포 전 검증(`test.yml` 의 job, `tests/runtime.sh`)을 고친다 | `spec_release-gate.md` §3·§6 |
| 추적성 검사(`spec-trace.sh`)의 태그·테스트 이름 판정을 고친다 | `spec_spec-trace.md` §3 |
| `/adk:init` 의 브랜치 최신 요구 선택을 고친다 | `spec_branch-strict.md` §3·§6 |
| `/adk:init` 인터뷰의 자리표시자 기본값을 고친다 | `spec_init-defaults.md` §3·§6 |
| chore 분류 기준·변경 범위(`/adk:verify` 3)·절차와 시험의 크기(통합 시험 상한, 스펙 대조 강도, 규칙 줄이기)·진행 구성(`/adk:tdd` 의 순서·분담·느린 확인, 진행 기록)을 고친다 | `spec_dev-flow.md` §3·§6 |
| 작업 습관 규칙(백그라운드 작업, 빈 출력, 버그 원인 확정, 소유자 지속 규칙, Refactor, 결함 등록 전 확인, 제목)을 고친다 | `spec_work-habits.md` §3·§6 |
| `verify.sh` 의 검증 명령 건너뛰기 판정·범위 파일을 고친다 | `spec_verify-skip.md` §3·§6 |
| 결정 페이지(`/adk:decide`)의 블록 구성·결정 모음·발행·`/adk:spec` 연결을 고친다 | `spec_decide.md` §3·§6 |
| 완전 자동화 실행(`/adk:auto`)·이어 가기 Stop hook 을 고친다 | `spec_auto-mode.md` §3·§6 |
| 세션 인계·새 세션으로 이관(`/adk:handoff`, 압축 뒤 알림 hook)을 고친다 | `spec_handoff.md` §3·§6 |
| `CLAUDE.md` 크기 상한, 작업별 규칙 문서(`.claude/guides/`)와 주입 hook 을 고친다 | `spec_context-guides.md` §3·§6 |
| 항상 확인할 상황 목록(init 인터뷰, 스펙·검증 대조)을 고친다 | `spec_situations.md` §3·§6 |
| 포트·기기 점유 절차를 고친다 | `spec_resources.md` §3 |
| 플러그인 차단 hook 의 실패 처리를 고친다 | `spec_plugin-hooks.md` §3·§6 |
| git hook 경로 안내·테스트의 git 설정 격리를 고친다 | `spec_hook-path.md` §3·§6 |
| CI·release 의 같은 트리 재검증 건너뛰기, mutation 범위·분할, 테스트 병렬, 검증 시간 신호를 고친다 | `spec_ci-speed.md` §3·§6 |
