#!/bin/sh
set -eu
cli="$1"
case "$cli" in /*) ;; *) cli="$(pwd)/$cli" ;; esac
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
  [ "$(wc -l < "$scratch/err" | tr -d ' ')" = "1" ]
}

"$cli" --help | grep -q 'delete <id>'

# Plain scheduled task with history: delete returns pre-delete TaskRecord snapshot.
t=$("$cli" --json add "待清理任务甲" --notes "虚构备注" --date 2027-02-01)
tid=$(printf '%s' "$t" | plutil -extract id raw -o - -)
"$cli" --json reschedule "$tid" --date 2027-02-02 >/dev/null
"$cli" --json complete "$tid" >/dev/null
"$cli" --json reopen "$tid" >/dev/null

"$cli" --json delete "$tid" >"$scratch/deleted.json"
test "$(plutil -extract id raw -o - "$scratch/deleted.json")" = "$tid"
test "$(plutil -extract title raw -o - "$scratch/deleted.json")" = "待清理任务甲"
test "$(plutil -extract status raw -o - "$scratch/deleted.json")" = "open"
test "$(plutil -extract notes raw -o - "$scratch/deleted.json")" = "虚构备注"
test "$(plutil -extract scheduledStart raw -o - "$scratch/deleted.json")" = "2027-02-02"
expect_err 2 not_found task "$tid"
expect_err 2 not_found history "$tid"
test "$("$cli" --json list | jget 'import sys,json; print(sum(1 for x in json.load(sys.stdin) if x["id"]=='"$tid"'))')" = "0"
test "$("$cli" --json day 2027-02-01 | jget 'import sys,json; d=json.load(sys.stdin); print(sum(1 for x in d["items"] if x["id"]=='"$tid"'), sum(1 for m in d["movedAway"] if m["taskID"]=='"$tid"'))')" = "0 0"
test "$("$cli" --json day 2027-02-02 | jget 'import sys,json; print(sum(1 for x in json.load(sys.stdin)["items"] if x["id"]=='"$tid"'))')" = "0"
test "$("$cli" --json range 2027-02-01 2027-02-03 | jget 'import sys,json; print(sum(1 for x in json.load(sys.stdin) if x["id"]=='"$tid"'))')" = "0"

# Non-JSON output is one exact concise Chinese line (single space after #id).
plain=$("$cli" --json add "临时文本任务")
plain_id=$(printf '%s' "$plain" | plutil -extract id raw -o - -)
text_out=$("$cli" delete "$plain_id")
test "$text_out" = "已删除 #$plain_id 临时文本任务"
expect_err 2 not_found delete "$plain_id"

# Double-dash literal separator positive case.
dash_t=$("$cli" --json add "分隔符删除任务")
dash_id=$(printf '%s' "$dash_t" | plutil -extract id raw -o - -)
"$cli" --json delete -- "$dash_id" | plutil -extract id raw -o - - | grep -qx "$dash_id"
expect_err 2 not_found task "$dash_id"

# Delete goal detaches action/subtask across processes with revision+1; entities survive.
wid=$("$cli" --json add "周目标草稿" --week 2027-02-01 | plutil -extract id raw -o - -)
aid=$("$cli" --json add "关联行动甲" --goal "$wid" --date 2027-02-03 | plutil -extract id raw -o - -)
sid=$("$cli" --json add "子任务甲" --parent "$wid" | plutil -extract id raw -o - -)
"$cli" --json delete "$wid" >"$scratch/delgoal.json"
test "$(plutil -extract id raw -o - "$scratch/delgoal.json")" = "$wid"
test "$("$cli" --json task "$aid" | jget 'import sys,json; d=json.load(sys.stdin); print("weekGoalID" not in d and d["status"]=="open" and d["revision"]==2)')" = "True"
test "$("$cli" --json task "$sid" | jget 'import sys,json; d=json.load(sys.stdin); print("parentTaskID" not in d and d["status"]=="open" and d["revision"]==2)')" = "True"
expect_err 2 not_found actions "$wid"
expect_err 2 not_found subtasks "$wid"
expect_err 2 not_found history "$wid"
"$cli" --json delete "$aid" >/dev/null
"$cli" --json delete "$sid" >/dev/null

# not_found and usage boundaries.
expect_err 2 not_found delete 999999
expect_err 2 not_found delete 0
expect_err 2 usage delete
expect_err 2 usage delete abc
expect_err 2 usage delete 1.5
expect_err 2 usage delete 99999999999999999999999999
expect_err 2 usage delete -1
expect_err 2 not_found delete 999991 999992
expect_err 2 usage delete 1 --unknown-flag
expect_err 2 usage delete 1 --title 改名
expect_err 2 usage delete 1 --date 2027-02-01
expect_err 2 usage delete 1 --clear
expect_err 2 usage delete 1 --notes x
expect_err 2 usage delete 1 --clear-notes

# Delete two specific IDs consecutively, keep untouched task intact.
k1=$("$cli" --json add "连删一号" | plutil -extract id raw -o - -)
k2=$("$cli" --json add "连删二号" | plutil -extract id raw -o - -)
keep=$("$cli" --json add "保留任务" | plutil -extract id raw -o - -)
"$cli" --json delete "$k1" >/dev/null
"$cli" --json delete "$k2" >/dev/null
expect_err 2 not_found task "$k1"
expect_err 2 not_found task "$k2"
test "$("$cli" --json task "$keep" | plutil -extract title raw -o - -)" = "保留任务"
"$cli" --json delete "$keep" >/dev/null

# Overdue task disappears from overdue after delete.
ov=$("$cli" --json add "逾期清理样例" --date 2027-01-10)
ov_id=$(printf '%s' "$ov" | plutil -extract id raw -o - -)
test "$("$cli" --json overdue --as-of 2027-02-01 | jget 'import sys,json; print(sum(1 for x in json.load(sys.stdin) if x["id"]=='"$ov_id"'))')" = "1"
"$cli" --json delete "$ov_id" >/dev/null
test "$("$cli" --json overdue --as-of 2027-02-01 | jget 'import sys,json; print(sum(1 for x in json.load(sys.stdin) if x["id"]=='"$ov_id"'))')" = "0"

# Write-test cleanup scenario restores status.taskCount to its initial value.
base_count=$("$cli" --json status | plutil -extract taskCount raw -o - -)
cg=$("$cli" --json add "LL清理临时目标" | plutil -extract id raw -o - -)
ids="$cg"
i=1
while [ "$i" -le 15 ]; do
    if [ "$i" -le 5 ]; then
        new_id=$("$cli" --json add "LL验收测试-循环-$i" --date 2027-02-05 --goal "$cg" | plutil -extract id raw -o - -)
    elif [ "$i" -le 8 ]; then
        new_id=$("$cli" --json add "LL验收测试-循环-$i" --date 2027-02-05 --parent "$cg" | plutil -extract id raw -o - -)
    else
        new_id=$("$cli" --json add "LL验收测试-循环-$i" --date 2027-02-05 | plutil -extract id raw -o - -)
    fi
    ids="$ids $new_id"
    i=$((i + 1))
done
for id in $ids; do
    "$cli" --json delete "$id" >/dev/null
done
test "$("$cli" --json status | plutil -extract taskCount raw -o - -)" = "$base_count"
test "$("$cli" --json list | jget 'import sys,json; print(sum(1 for x in json.load(sys.stdin) if x["title"].startswith("LL验收测试-") or x["title"]=="LL清理临时目标"))')" = "0"
db="$LOVELIFE_DATA_DIR/LoveLife.sqlite"
test "$(sqlite3 "$db" 'PRAGMA integrity_check')" = "ok"
test "$(sqlite3 "$db" 'SELECT count(*) FROM pragma_foreign_key_check')" = "0"
