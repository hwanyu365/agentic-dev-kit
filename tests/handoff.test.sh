#!/bin/sh
# 인계·이관 절차를 적은 스킬 문서에 판단 기준과 안전 순서가 남아 있는지 검사한다.
. "$(dirname "$0")/git-env.sh"
. "$(dirname "$0")/fail-fast.sh"
R=$(cd "$(dirname "$0")/.." && pwd)
s=$R/plugins/adk/skills/handoff/SKILL.md
c=$R/plugins/adk/skills/ship/cleanup.md
fail=0

# frontmatter 의 설명에 같은 낱말이 있어도 통과하지 않게 본문의 절만 본다.
section() { awk -v h="## $1" 'index($0, h) == 1 { on = 1; next } /^## / { on = 0 } on' "$s"; }
has() { # TC 절 고정문자열
  section "$2" | grep -qF -- "$3" || { echo "FAIL $1 '$2' 절: '$3' 없음"; failed; }
}

w='쓰기 전 조회'
has TC#170 "$w" '쓰기 직전에 기존 파일을 다시 읽는다'
has TC#170 "$w" '다른 세션의 항목은 보존한다'
f='양식'
for x in '진행 중' '다음 단계' '미커밋 변경' '## 결정' '제약' '답을 기다리는 질문' '## 확인하지 못한 것' '무관한 내용은 쓰지 않는다'; do
  awk '/^## 양식/ { on = 1 } /^## 판단/ { on = 0 } on' "$s" | grep -qF -- "$x" || { echo "FAIL TC#170 '$f' 절: '$x' 없음"; failed; }
done
j='판단'
for x in '작업 단위가 끝났을 때, 압축이 일어난 뒤, 지금 작업과 무관한 요청' '지금 대화의 내용에 기대면 이어 간다' '길이만으로 넘기지 않는다' '압축이 일어났거나 다음 작업이 지금까지의 작업과 무관하면 새 세션' '이유를 한 줄로 알리고' '이어 가면 알리지 않는다' '넘길 다음 작업이 없으면 인계만' '작업 단위 경계에서 넘긴다'; do
  has TC#170 "$j" "$x"
done
n=$(wc -c < "$s" | tr -d ' ')
[ "$n" -le 11000 ] || { echo "FAIL TC#170 SKILL.md ${n}바이트 > 11000"; failed; }

t='이관'
for x in '`/adk:auto`) 중이면 이관하지 않고 인계만' '세션을 열거나 보관하는 도구가 없으면' 'deferred 도구를 찾아본 뒤' '한두 줄로 안내하고 멈춘다' '서브에이전트는 대신이 아니다' \
  '백그라운드 작업·서브에이전트가 돌고 있으면 끝난 뒤' '소유자에게 한 번 묻는다' '거절하면' '`user_asked`, `fresh`, `use_worktree: false`' '저장소 최상위' '인계의 첫 할 일부터 이어 가라' '이 세션은 파일을 고치지 않는다' \
  '메시지를 받기 전에는 보관하지 않는다' '삭제하지 않는다' '보관하지 않고 그대로 이어 가며' '넘긴 작업은 이 세션에서 하지 않고' '분리가 거부되면 보관하지 않고' '`get_session` 의 `self`' '직접 보관하라고 안내' '그 OS 의 절대 경로 표기'; do
  has TC#171 "$t" "$x"
done
# 묻기 → 시작 → 수신 → 분리 → 보관 순서가 바뀌면 동의 없이 열리거나 새 세션이 함께 보관된다.
order=$(section "$t" | grep -oE '^[0-9]+\. (소유자에게 한 번 묻는다|`start_session`|새 세션의 첫 할 일을|`detach_session`|`archive_session`)' | tr '\n' ' ')
want='3. 소유자에게 한 번 묻는다 4. `start_session` 5. 새 세션의 첫 할 일을 6. `detach_session` 7. `archive_session` '
[ "$order" = "$want" ] || { echo "FAIL TC#171 이관 순서: $order"; failed; }

for x in '보고를 마친 뒤' '`/adk:handoff`' '새 세션'; do
  grep -qF -- "$x" "$c" || { echo "FAIL TC#173 cleanup.md: '$x' 없음"; failed; }
done

[ $fail -eq 0 ] && echo PASS || exit 1
