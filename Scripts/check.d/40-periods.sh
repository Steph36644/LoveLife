#!/bin/sh
set -eu
cli="$1"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export LOVELIFE_DATA_DIR="$scratch/data"

expect_err() {
  want_exit="$1"; want_code="$2"; shift 2
  actual=0
  "$cli" --json "$@" >"$scratch/out" 2>"$scratch/err" || actual=$?
  [ "$actual" -eq "$want_exit" ] && [ ! -s "$scratch/out" ]
  [ "$(plutil -extract error raw -o - "$scratch/err")" = "$want_code" ]
}

test "$("$cli" --json review day 2027-01-31)" = '{"periodKey":"2027-01-31","periodType":"day","reviewText":""}'
"$cli" --json review-set day 2027-01-31 "日复盘原文" >/dev/null
"$cli" --json review-set week 2027-01-28 "周复盘" | plutil -extract periodKey raw -o - - | grep -qx '2027-01-25'
"$cli" --json review-clear week 2027-01-28 >/dev/null
test "$("$cli" --json review week 2027-01-28)" = '{"periodKey":"2027-01-25","periodType":"week","reviewText":""}'
test "$("$cli" --json review day 2027-01-31)" = '{"periodKey":"2027-01-31","periodType":"day","reviewText":"日复盘原文"}'

"$cli" --json number-set week 2027-01-25 资金 0 | /usr/bin/python3 -c 'import sys,json; v=json.load(sys.stdin)["values"]; assert v["资金"] == 0'
test "$("$cli" --json numbers week 2027-02-01)" = '{"periodKey":"2027-02-01","periodType":"week","values":{}}'
"$cli" --json number-set month 2027-01 资金 2.5 >/dev/null
"$cli" --json number-set week 2027-01-25 资金 2.5 >/dev/null
"$cli" --json number-set month 2027-01 资金 0 | /usr/bin/python3 -c 'import sys,json; v=json.load(sys.stdin)["values"]; assert v["资金"] == 0 and "资金" in v'
"$cli" --json number-clear month 2027-01 资金 | /usr/bin/python3 -c 'import sys,json; assert json.load(sys.stdin)["values"] == {}'

before="$(sqlite3 "$LOVELIFE_DATA_DIR/LoveLife.sqlite" 'SELECT count(*) FROM period_numbers')"
expect_err 2 invalid_period number-set day 2027-01-31 资金 1
expect_err 2 invalid_period number-set day 2027-01-31 资金 nan
expect_err 2 invalid_period number-clear day 2027-01-31 资金
expect_err 2 invalid_period numbers day 2027-01-31
after="$(sqlite3 "$LOVELIFE_DATA_DIR/LoveLife.sqlite" 'SELECT count(*) FROM period_numbers')"
test "$after" = "$before"
expect_err 2 invalid_period review-set year 2027-01 跨年
expect_err 2 invalid_period number-set year 2027-01-25 资金 nan
expect_err 2 invalid_number number-set week 2027-01-25 资金 nan
expect_err 2 invalid_number number-set week 2027-01-25 负债 -inf
expect_err 2 invalid_number number-set week 2027-01-25 负债 -abc
expect_err 2 invalid_field number-set week 2027-01-25 '' 3
expect_err 2 usage review day
expect_err 2 usage number-set week 2027-01-25 资金
expect_err 2 usage number-set week 2027-01-25 资金 1 --unknown
test "$("$cli" --json numbers week 2027-01-25)" = '{"periodKey":"2027-01-25","periodType":"week","values":{"资金":2.5}}'
"$cli" --json number-set week 2027-01-25 负债 -100 >/dev/null
"$cli" --json number-set week 2027-01-25 负债 -2.5 | /usr/bin/python3 -c 'import sys,json; assert json.load(sys.stdin)["values"]["负债"] == -2.5'
