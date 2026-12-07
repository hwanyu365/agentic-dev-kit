#!/bin/sh
# tests/*.test.sh 가 사용자 git 설정과 격리되어 도는지 본다.
. "$(dirname "$0")/git-env.sh"
D=$(cd "$(dirname "$0")" && pwd)
fail=0
r=$(mktemp -d); trap 'rm -rf "$r"' EXIT
t() { [ "$2" = "$3" ] || { echo "FAIL $1: 기대 $3, 실제 $2"; fail=1; }; }

for f in "$D"/*.test.sh; do
  grep -qF '. "$(dirname "$0")/git-env.sh"' "$f" || { echo "FAIL TC#138 ${f##*/} 가 git-env.sh 를 읽지 않음"; fail=1; }
done

printf '[core]\n\thooksPath = /elsewhere\n' > "$r/g"
git init -q "$r/p" || { echo "FAIL TC#138 준비"; exit 1; }
# 대조: 격리하지 않으면 바깥 전역 값이 보인다 → 아래 판정이 공허하지 않다
t "TC#138 격리 전 바깥 전역 값" "$(cd "$r/p" && GIT_CONFIG_GLOBAL="$r/g" git config --get core.hooksPath)" /elsewhere
iso() { (cd "$r/p" && GIT_CONFIG_GLOBAL="$r/g" GIT_CONFIG_PARAMETERS="'core.hookspath'='/x'" GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=/y sh -c '. "$1"; shift; "$@"' _ "$D/git-env.sh" "$@"); }
t "TC#138 격리 뒤 hook 경로 비어 있음" "$(iso git config --get core.hooksPath)" ""
t "TC#138 전역 user 없이 커밋" "$(iso git commit -q --allow-empty -m x >/dev/null 2>&1; echo $?)" 0
[ $fail -eq 0 ] && echo PASS || exit 1
