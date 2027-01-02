# PR

- `CLAUDE.md` 의 규칙 중 PR 을 만들 때 필요한 것이다. 그 명령을 처음 쓸 때 hook 이 컨텍스트에 넣는다.

- 다른 열린 PR 에 의존하는 PR 은 `gh stack` 으로 스택에 묶고 `gh stack merge` 로 merge 한다 (`/adk:ship` merge.md "스택"). `gh-stack` 확장이 없으면 설치를 안내하고 멈춘다. 스택 전체가 승인된 뒤 새 지적이 오면 두 선택지(다시 쌓아 반영·재승인 / 먼저 merge 하고 후속 PR)를 보고하고, 다시 쌓아 승인이 풀린 PR 은 지적이 없던 PR 도 재리뷰를 요청한다.
