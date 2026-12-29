#!/bin/sh
set -eu
cli="$1"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export LOVELIFE_DATA_DIR="$scratch/data"

jget() { /usr/bin/python3 -c "$1"; }
expect_err() {
  want_exit="$1"; want_code="$2"; shift 2
  actual=0
  "$cli" --json "$@" >"$scratch/out" 2>"$scratch/err" || actual=$?
  [ "$actual" -eq "$want_exit" ]
  [ ! -s "$scratch/out" ]
  [ "$(plutil -extract error raw -o - "$scratch/err")" = "$want_code" ]
}

w=$("$cli" --json add "做一张观星卡" --week 2027-02-01)
wid=$(printf '%s' "$w" | plutil -extract id raw -o - -)
test "$(printf '%s' "$w" | plutil -extract weekKey raw -o - -)" = "2027-02-01"
d=$("$cli" --json add "画出星座轮廓" --date 2027-02-01 --goal "$wid")
did=$(printf '%s' "$d" | plutil -extract id raw -o - -)
test "$(printf '%s' "$d" | plutil -extract scheduledEnd raw -o - -)" = "2027-02-01"
test "$("$cli" --json actions "$wid" | jget 'import sys,json; print([x["id"] for x in json.load(sys.stdin)]==['"$did"'])')" = "True"
"$cli" --json clear-goal "$did" >/dev/null
test "$("$cli" --json actions "$wid")" = "[]"
"$cli" --json set-goal "$did" "$wid" >/dev/null

r=$("$cli" --json add "折观星卡" --from 2027-01-30 --to 2027-02-01)
rid=$(printf '%s' "$r" | plutil -extract id raw -o - -)
test "$("$cli" --json range 2027-01-31 2027-02-02 | jget 'import sys,json; print(sum(1 for t in json.load(sys.stdin) if t["id"]=='"$rid"'))')" = "1"
test "$("$cli" --json day 2027-01-29 | jget 'import sys,json; print(len(json.load(sys.stdin)["items"]))')" = "0"
test "$("$cli" --json overdue --as-of 2027-02-01)" = "[]"
test "$("$cli" --json overdue --as-of 2027-02-02 | jget 'import sys,json; print(len(json.load(sys.stdin)))')" = "2"
test "$("$cli" --json overdue --as-of 2027-02-02 --fields id,scheduledEnd | jget 'import sys,json; a=json.load(sys.stdin); print(len(a)==2 and all(set(x)=={"id","scheduledEnd"} for x in a))')" = "True"

test "$("$cli" --json day 2027-02-01 | jget 'import sys,json; print(any("notes" in x for x in json.load(sys.stdin)["items"]))')" = "False"
test "$("$cli" --json week 2027-02-03 | jget 'import sys,json; print("reviewText" in json.load(sys.stdin))')" = "False"

test "$("$cli" --json range 2027-02-01 2027-02-01 --fields id,title,scheduledStart,scheduledEnd | jget 'import sys,json; a=json.load(sys.stdin); print(all(set(x)=={"id","title","scheduledStart","scheduledEnd"} for x in a) and len(a)>=1)')" = "True"
test "$("$cli" --json range 2027-02-01 2027-02-01 --fields id,weekKey | jget 'import sys,json; a=json.load(sys.stdin); print(all(set(x)=={"id","weekKey"} for x in a) and any(x["weekKey"] is None for x in a))')" = "True"
test "$("$cli" --json day 2027-02-01 --fields id,scheduledStart | jget 'import sys,json; a=json.load(sys.stdin); print(all(set(x)=={"id","scheduledStart"} for x in a["items"]))')" = "True"
test "$("$cli" --json week 2027-02-03 --fields id,weekKey | jget 'import sys,json; a=json.load(sys.stdin); print(all(set(x)=={"id","weekKey"} for x in a["items"]))')" = "True"
expect_err 2 usage range 2027-02-01 2027-02-02 --fields id,notes
expect_err 2 usage task "$did" --fields id

"$cli" --json reschedule "$wid" --date 2027-02-01 >/dev/null
test "$("$cli" --json day 2027-02-01 | /usr/bin/python3 -c 'import sys,json; print(sum(1 for x in json.load(sys.stdin)["items"] if x["id"]=='"$wid"'))')" = "1"
"$cli" --json reschedule "$did" --date 2027-02-03 >/dev/null
test "$("$cli" --json day 2027-02-01 | /usr/bin/python3 -c 'import sys,json; d=json.load(sys.stdin); ids=[x["id"] for x in d["items"]]; print('"$did"' in ids, any(m["taskID"]=='"$did"' for m in d["movedAway"]))')" = "False True"
test "$("$cli" --json day 2027-02-03 | /usr/bin/python3 -c 'import sys,json; print(any(x["id"]=='"$did"' for x in json.load(sys.stdin)["items"]))')" = "True"

test "$("$cli" --json complete "$did" | plutil -extract status raw -o - -)" = "completed"
test "$("$cli" --json reopen "$did" | plutil -extract status raw -o - -)" = "open"
test "$("$cli" --json complete "$did" | plutil -extract status raw -o - -)" = "completed"
"$cli" --json cancel "$wid" >/dev/null
test "$("$cli" --json task "$did" | plutil -extract status raw -o - -)" = "completed"
expect_err 2 task_cycle set-parent "$did" "$did"

p=$("$cli" --json add "父任务" | plutil -extract id raw -o - -)
c=$("$cli" --json add "子任务" | plutil -extract id raw -o - -)
"$cli" --json set-parent "$c" "$p" >/dev/null
test "$("$cli" --json subtasks "$p" | /usr/bin/python3 -c 'import sys,json; print(len(json.load(sys.stdin)))')" = "1"
expect_err 2 task_cycle set-parent "$p" "$p"
"$cli" --json clear-parent "$c" >/dev/null
test "$("$cli" --json subtasks "$p")" = "[]"

q=$("$cli" --json add "第二件日事" --date 2027-02-01 | plutil -extract id raw -o - -)
day_json=$("$cli" --json day 2027-02-01)
rev_csv=$(printf '%s' "$day_json" | /usr/bin/python3 -c 'import sys,json; print(",".join(str(x["id"]) for x in reversed(json.load(sys.stdin)["items"])))')
want_n=$(printf '%s' "$day_json" | /usr/bin/python3 -c 'import sys,json; print(len(json.load(sys.stdin)["items"]))')
test "$want_n" -ge 2
"$cli" --json reorder "day:2027-02-01" "$rev_csv" | plutil -extract count raw -o - - | grep -qx "$want_n"
test "$("$cli" --json reorder "day:2027-02-01" "$rev_csv" | plutil -extract ok raw -o - -)" = "true"
"$cli" reorder "day:2027-02-01" "$rev_csv" | grep -q '已重排'
test "$("$cli" --json day 2027-02-01 | /usr/bin/python3 -c 'import sys,json; print(",".join(str(x["id"]) for x in json.load(sys.stdin)["items"]))')" = "$rev_csv"
expect_err 2 conflict reorder "day:2027-02-01" "$wid"
expect_err 2 not_found task 999999
expect_err 2 not_found actions 999999

"$cli" --json clear-week "$wid" >/dev/null
test "$("$cli" --json week 2027-02-01 | /usr/bin/python3 -c 'import sys,json; print(any(x["id"]=='"$wid"' for x in json.load(sys.stdin)["items"]))')" = "False"
"$cli" --json set-week "$wid" 2027-02-03 >/dev/null
test "$("$cli" --json task "$wid" | plutil -extract weekKey raw -o - -)" = "2027-02-01"
"$cli" --json clear-week "$wid" >/dev/null
"$cli" --json set-month "$wid" 2027-02 >/dev/null
test "$("$cli" --json month 2027-02 | /usr/bin/python3 -c 'import sys,json; print(any(x["id"]=='"$wid"' for x in json.load(sys.stdin)["items"]))')" = "True"
test "$("$cli" --json month 2027-02 --fields id,monthKey | jget 'import sys,json; a=json.load(sys.stdin); print(all(set(x)=={"id","monthKey"} for x in a["items"]))')" = "True"
"$cli" --json clear-month "$wid" >/dev/null
test "$("$cli" --json month 2027-02 | jget 'import sys,json; print(json.load(sys.stdin)["items"]==[])')" = "True"
expect_err 2 invalid_period set-month "$wid" 2027-13

"$cli" --json reschedule "$rid" --clear >/dev/null
test "$("$cli" --json task "$rid" | jget 'import sys,json; print("scheduledStart" not in json.load(sys.stdin))')" = "True"
"$cli" --json reschedule "$rid" --from 2027-02-06 --to 2027-02-07 >/dev/null
test "$("$cli" --json task "$rid" | plutil -extract scheduledEnd raw -o - -)" = "2027-02-07"
expect_err 2 usage reschedule "$rid" --date 2027-02-01 --clear
expect_err 2 usage add "缺结束日" --from 2027-02-01

multi=$'第一行\n第二行'
"$cli" --json update "$did" --title "新星图" --notes "$multi" >/dev/null
test "$("$cli" --json task "$did" | plutil -extract title raw -o - -)" = "新星图"
test "$("$cli" --json task "$did" | plutil -extract notes raw -o - -)" = "$multi"
test "$("$cli" --json history "$did" | /usr/bin/python3 -c 'import sys,json; h=json.load(sys.stdin); print(any("第二行" in json.dumps(x) for x in h))')" = "False"
"$cli" --json update "$did" --clear-notes >/dev/null
test "$("$cli" --json task "$did" | plutil -extract notes raw -o - -)" = ""
expect_err 2 usage update "$did"

future_dir="$scratch/future-db"
mkdir -p "$future_dir"
sqlite3 "$future_dir/LoveLife.sqlite" "CREATE TABLE t(x); PRAGMA application_id = 1280724038; PRAGMA user_version = 9999;"
actual=0
LOVELIFE_DATA_DIR="$future_dir" "$cli" --json day 2027-02-01 >"$scratch/fout" 2>"$scratch/ferr" || actual=$?
test "$actual" = "4"
test ! -s "$scratch/fout"
test "$(plutil -extract error raw -o - "$scratch/ferr")" = "incompatible_database"
