# merge 게이트

- `CLAUDE.md` 의 규칙 중 PR 을 merge 할 때 필요한 것이다. 그 명령을 처음 쓸 때 hook 이 컨텍스트에 넣는다.

- `.claude/hooks/merge-gate.sh` 의 판정
  - gh 명령에 merge 글자가 보이면 `gh pr merge`·`gh stack merge` 이거나 허용 하위 명령이어야 한다. 그 밖의 명령(허용 명령 `git`·`echo`·`grep` 등 제외)은 낱말 `merge` 또는 `gh…merge` 가 보이면 막는다. gh 하위 명령 자리의 확장과, 명령에 gh 가 보이는 해석 실패도 막는다 (hook 입력의 `cwd`·`transcript_path` 는 보지 않는다).
  - Dependabot PR(작성자 `app/dependabot`)은 리뷰 방식과 관계없이 세션 gh 계정의 요약도 인정한다. 대신 모든 커밋이 Dependabot 작성이고 GitHub(`web-flow`)가 서명한 커밋이며 모든 업데이트가 patch·minor 여야 한다 → 세션이 그 브랜치에 더한 코드를 스스로 승인하지 못한다.
  - `gh pr merge` 의 플래그는 허용 목록(`-d`·`--match-head-commit`·`-t`·`-b`·`-F`·`-A`)과 머지 방식의 플래그(`squash` 는 `-s`·`--squash`, `rebase` 는 `-r`·`--rebase`, `merge` 는 `-m`·`--merge`)만 받고, 머지 방식의 플래그가 있어야 한다 → `--admin`(브랜치 보호 우회)·`--auto`(판정 뒤 다른 시점에 merge)·짧은 옵션 묶음 등은 막는다.
  - `gh pr merge` 인자의 따옴표 밖 확장(`-b $X`)은 쪼개져 플래그가 될 수 있어 막는다. 값 자리의 따옴표 안 확장(`-b "$BODY"`)은 통과한다. 앞에서 확장 낱말을 `export` 한 뒤의 merge 도 막는다 (`export $V` 가 `GH_REPO` 를 정할 수 있다).
  - 스택 PR 은 `gh stack merge <PR 또는 스택 번호> --<머지 방식>` 만 받는다(`--merge-method <머지 방식>`·`-y`·`--yes` 허용) → 번호 없는 형태·다른 merge 방식·허용 밖 플래그는 막는다. 대상은 GitHub 에서 정한다: PR 번호면 그 스택의 아래부터 그 PR 까지, 스택 번호면 스택 전부. merge 될 PR 마다 CI 통과, 현재 head 요약, Blocking 0건을 확인하고, 닫힌 PR·스택에 없는 PR·Dependabot PR 이 대상이면 막는다.
    - 막지 못하는 범위: `gh stack merge` 는 검사한 head 를 고정하지 못한다 → 검사 뒤 끼어든 push 는 통과한다. 커밋 메시지를 지정할 수 없어 squash·merge commit 의 메시지는 GitHub 기본값이다.
  - 막지 못하는 범위: 스크립트 파일·gh alias 안의 merge, 글자를 감춘 merge, REST API 직접 호출(`curl … /pulls/N/merge` 등), REST API 로 Dependabot 브랜치에 만든 커밋(GitHub 가 `web-flow` 로 서명하고 작성자는 요청이 정한다). 브랜치 보호(CI 필수)가 있으면 그것이 최종 경계이고, 없는 저장소는 이 게이트가 유일한 경계다.
