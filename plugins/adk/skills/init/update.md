# 6. 갱신 (`--update`)

- 이미 적용된 저장소를 현재 템플릿에 맞춘다. 템플릿 이전 구조로 적용된 저장소도 같은 절차를 따른다.
- 작업 트리가 깨끗한지 확인하고, 저장소의 GIT 규칙대로 chore 이슈·워크트리를 만든 뒤 그 안에서 한다.

## 6-1. 현재 값 읽기

- 자리표시자 값을 적용된 파일에서 읽는다. 템플릿의 자리표시자 줄과 같은 자리에 있는 값이다.

| 자리표시자 | 읽는 곳 |
| --- | --- |
| `{{PROJECT}}`·`{{SUMMARY}}` | `CLAUDE.md` 첫 제목과 그 아래 문단 |
| `{{OWNER_REPO}}` | `gh repo view --json nameWithOwner` |
| `{{SITUATIONS}}` | `CLAUDE.md` 의 "항상 확인할 상황" 절 목록. `<!-- 항상 확인할 상황: 없음 -->` 줄이 있으면 없음. 절도 그 줄도 없으면 2 의 방식으로 묻는다 |
| `{{STACK}}`·`{{TEST_LOCATION}}` | `CLAUDE.md` 의 같은 절 |
| `{{VERIFY_CMD}}` | `.claude/hooks/verify.sh`, 없으면 `ci.yml` 의 검증 step |
| `{{VERIFY_ALLOWED_TOOLS}}` | `.claude/settings.json` allow 중 검증 명령 항목 |
| `{{SECRET_FILES_REGEX}}` | `.github/secret-files.regex` 의 기본 목록 밖 줄 |
| `{{VERIFY_SKIP_PATHS}}` | `.github/verify-skip-paths` 의 빈 줄·`#` 줄 밖 줄. 파일이 없으면 없음을 기본값으로 묻는다 |
| `{{CI_SETUP}}`·`{{RELEASE_CMD}}` | `ci.yml`·`release.yml` 의 해당 step |
| `{{MATURITY}}`·`{{AUTONOMY}}` | `CLAUDE.md` 의 성숙도·자율 범위 절 제목 |
| `{{BRANCH_STRICT}}` | `CLAUDE.md` GIT 절 브랜치 보호 줄의 `브랜치 최신 요구:` 바로 뒤 백틱 값 (그 뒤 괄호는 설명). 없으면 브랜치 보호·ruleset 의 strict 현재 값을 기본값으로 묻는다 |
| `{{BASE_BRANCH}}`·`{{MERGE_METHOD}}` | `CLAUDE.md` GIT 절의 `개발 브랜치:`·`머지 방식:` 바로 뒤 백틱 값. 없으면 2 의 기본값으로 묻는다 |
| `{{REVIEWER}}` | `CLAUDE.md` 의 리뷰 줄. 없으면 `claude-review.yml` 이 있으면 `github`, 없으면 `local` 을 기본값으로 묻는다 |

- 읽은 값은 표로 보여 주고 확인받는다.
- 읽은 값이 2의 기본값 규칙을 어기면 규칙대로 고친 값을 제안한다 → 예: 검증 명령 권한의 앞부분 와일드카드는 publish·install 까지 연다.
- 읽지 못한 값과 이번 템플릿에 새로 생긴 자리표시자만 2의 방식으로 묻는다. 기본값을 만들려고 1의 코드 읽기(스택·검증 명령·테스트 위치)는 한다.
  - 값이 두 곳에서 다르면(예: `verify.sh` 와 `ci.yml` 의 검증 명령) 고르지 않고 둘 다 보여 주고 묻는다.

## 6-2. 렌더링과 비교

- 읽은 값으로 템플릿을 임시 디렉터리에 3의 규칙대로 렌더링한다.
- 렌더링한 파일마다 저장소 파일과 비교해 분류한다.

| 분류 | 처리 |
| --- | --- |
| 같음 | 건너뜀 |
| 저장소에 없음 | 새 파일로 추가 |
| 다름 | diff 를 보여 주고 병합 |
| `docs/specification.md`·`docs/spec_*.md` | 비교하지 않고 고치지도 않음 → 처음 적용 뒤에는 프로젝트가 쓰는 문서다. 형식 위반은 4의 형식 이전으로 |

- `CLAUDE.md` 에서 `.claude/guides/` 로 옮겨진 절에 저장소가 고치거나 더한 줄이 있으면 guides 의 같은 자리에 옮길지 묻는다 → `CLAUDE.md` 의 옛 줄만 지우면 저장소가 정한 내용이 사라진다.
- 병합할 때 새 렌더에 있는 줄은 템플릿을 따른다. 단 같은 자리를 저장소가 고친 줄은 아래처럼 묻는다.
  - 새 렌더의 줄과 짝지어 보여 주고 어느 쪽을 둘지 묻는다 → 고친 내용이 조용히 원문으로 돌아가거나 두 버전이 함께 남지 않게 한다.
- 그 밖에 저장소에만 있는 줄은 남기지도 지우지도 않고 목록으로 보여 주며 남길지 묻는다. 기본값을 동의로 간주하지 않는다.
  - 저장소가 따로 넣은 줄인지, 옛 템플릿·옛 값이 만든 줄인지 새 렌더 하나로는 가를 수 없다.
  - 플러그인 저장소(`hwanyu365/agentic-dev-kit`) 클론이 있으면 그 줄을 템플릿 이력에서 찾는다 (`git log -S '<줄>' -- plugins/adk/template plugins/add/template`). 나오면 옛 템플릿 문구다. 자리표시자가 치환된 줄은 이력에 없으므로 안 나와도 저장소가 넣은 줄로 단정하지 않는다.
  - 템플릿 이전 구조의 저장소는 대부분이 이 경우다 → 줄 대신 절 단위로 묶어 새 렌더의 대응 절과 함께 보여 준다.
- 6-1 에서 값을 바꿨으면 옛 값으로 3이 더하거나 남기던 것을 제거 후보로 먼저 보여 준다.
  - 예: `REVIEWER` 를 `local` 로 바꾸면 `claude.yml`·`claude-review.yml` 과 `@claude` 글머리
- 현재 값으로는 3이 복사하지 않는 파일이 저장소에 있으면 제거 후보로 묻는다. 위에서 이미 물은 것은 뺀다.
- 템플릿에 없는 기존 파일(예전 hook·워크플로 등)은 지우지 않고 목록만 보고한다.
- 이전 플러그인 이름(`add`)으로 적용된 저장소
  - 저장소에만 있는 줄의 `/add:`·`add:reviewer`·`add:spec-verifier` 는 `/adk:`·`adk:` 로 바꾸는 것을 기본값으로 제안한다 → 옛 명령은 더 이상 없다.
  - main 클론의 `.add/` 를 `.adk/` 로 옮긴다 (`mv`). git 이 무시하는 로컬 폴더라 커밋 대상이 아니고, SessionStart hook 은 `.adk/handoff.md` 만 읽는다.

## 6-3. 확인과 보고

- 4의 확인을 그대로 한다. 템플릿 YAML 을 바꿨으면 YAML 파싱도 확인한다.
- 5의 "사람이 할 일" 은 항목마다 현재 설정을 조회해 이미 된 것을 뺀다.
  - 예: 브랜치 보호(`gh api repos/{owner}/{repo}/branches/<개발 브랜치>/protection`), Dependabot 알림(`gh api repos/{owner}/{repo}/vulnerability-alerts`, 204 면 켜짐)
  - 브랜치 최신 요구는 고른 `{{BRANCH_STRICT}}` 값과 브랜치 보호·ruleset 의 현재 값을 비교해 다르면 "사람이 할 일" 에 넣는다. 재승인이 생기는 저장소에서 켬을 고르면 [strict.md](strict.md) 의 끄는 이유를 함께 보여 준다.
    - 켜짐 여부: 브랜치 보호의 `required_status_checks.strict`, ruleset 의 `required_status_checks` 규칙 `strict_required_status_checks_policy`
- 세션 보고 표기는 갱신한 CLAUDE.md 자율 범위 절의 보고 규칙을 따른다 (`PR#N`·`GH#N` + 링크, 결론 먼저).
- 커밋·PR 은 그 저장소의 자율 범위 규칙을 따른다 (`/adk:ship`).
  - 갱신이 CLAUDE.md 의 자율 범위·성숙도 절을 바꾸면 그 저장소의 "먼저 묻는 예외" 대상이다 → 저장소 소유자가 직접 merge 한다. 문구만 바뀌고 값이 그대로여도 같다.
