# 브랜치 최신 요구 판정

`/adk:init` 5·6-3 이 `{{BRANCH_STRICT}}` 를 권할 때 쓰는 세부 기준이다.

- 재승인이 생기는 저장소: 승인이 필요하고(필요 승인 수 1 이상 또는 Code Owner 승인 필수), 새 push 때 승인 해제나 마지막 push 승인 중 하나가 켜져 있다. 아래 둘 중 하나라도 맞으면 해당한다.
  - 브랜치 보호(`gh api repos/{owner}/{repo}/branches/<개발 브랜치>/protection`)의 `required_pull_request_reviews`: `required_approving_review_count`, `require_code_owner_reviews`, `dismiss_stale_reviews`, `require_last_push_approval`
  - ruleset(`gh api repos/{owner}/{repo}/rules/branches/<개발 브랜치>`)의 `pull_request` 규칙: `required_approving_review_count`, `require_code_owner_review`, `dismiss_stale_reviews_on_push`, `require_last_push_approval`
  - 조회가 404(설정 없음)나 플랜 미지원 403 이 아닌 이유로 실패하면 해당으로 본다 → 모르는 채로 켜라고 권하지 않는다.
- 끄는 이유: PR 하나가 merge 될 때마다 열린 PR 전부가 rebase·push → 승인 해제 → 재승인 대기가 된다. 파일이 겹치지 않는 PR 도 같다.
- 끄면 합친 결과는 개발 브랜치 push CI 가 merge 뒤에 잡는다. merge 전에 막아야 하면 merge queue 를 쓸 수 있는지 먼저 조회한다 → PR 브랜치에 push 하지 않으므로 승인이 유지된다.
