# 실패를 기록한다. ADK_FAIL_FAST 가 있으면(mutation 실행기) 첫 실패에서 끝낸다 → 잡힌 mutation 이 나머지 사례를 돌지 않는다.
failed() {
  fail=1
  [ -z "${ADK_FAIL_FAST-}" ] || exit 1
}
