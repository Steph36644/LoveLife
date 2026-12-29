#!/bin/sh
set -eu
cli="$1"
case "$cli" in /*) ;; *) cli="$(pwd)/$cli" ;; esac
cd "$(dirname "$0")/../.."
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

# Release version consistency.
test "$("$cli" --json version | plutil -extract version raw -o - -)" = "0.1.0"
grep -A1 CFBundleShortVersionString Scripts/build-app.sh | grep -q '0.1.0'

# A12: six independent processes commit six unique tasks.
pids=""
i=1
while [ "$i" -le 6 ]; do
    "$cli" --json add "并发 $i" >"$scratch/add.$i.json" 2>"$scratch/add.$i.err" &
    pids="$pids $!"
    i=$((i + 1))
done
for pid in $pids; do
    wait "$pid"
done
"$cli" --json list >"$scratch/list.json"
/usr/bin/python3 -c 'import json,sys; rows=json.load(open(sys.argv[1])); assert len(rows)==6 and len({r["id"] for r in rows})==6' "$scratch/list.json"

# A13: proposal changes nothing; confirmation changes only the selected task.
yesterday=$(date -v-1d +%F)
tomorrow=$(date -v+1d +%F)
t1=$("$cli" --json add "昨日遗留甲" --date "$yesterday" | plutil -extract id raw -o - -)
t2=$("$cli" --json add "昨日遗留乙" --date "$yesterday" | plutil -extract id raw -o - -)
tr=$("$cli" --json add "跨昨天今天进行中" --from "$yesterday" --to "$tomorrow" | plutil -extract id raw -o - -)
"$cli" --json overdue --fields id,title,scheduledStart,scheduledEnd >"$scratch/ov.json"
/usr/bin/python3 -c 'import json,sys; arr=json.load(open(sys.argv[1])); ids={x["id"] for x in arr}; assert ids=={int(sys.argv[2]),int(sys.argv[3])} and int(sys.argv[4]) not in ids and all(set(x)=={"id","title","scheduledStart","scheduledEnd"} for x in arr)' "$scratch/ov.json" "$t1" "$t2" "$tr"

printf '{"dryRun":true,"operations":[{"op":"reschedule","taskID":%s,"start":"%s"}]}' "$t1" "$tomorrow" >"$scratch/dry.json"
"$cli" --json batch --file "$scratch/dry.json" | /usr/bin/python3 -c 'import sys,json; d=json.load(sys.stdin); assert d["committed"] is False and d["results"][0]["status"]=="planned"'
test "$("$cli" --json task "$t1" | plutil -extract scheduledStart raw -o - -)" = "$yesterday"

printf '{"operations":[{"op":"reschedule","taskID":%s,"start":"%s"}]}' "$t1" "$tomorrow" >"$scratch/confirm.json"
"$cli" --json batch --file "$scratch/confirm.json" | /usr/bin/python3 -c 'import sys,json; d=json.load(sys.stdin); assert d["committed"] is True and d["results"][0]["status"]=="applied"'
test "$("$cli" --json task "$t1" | plutil -extract scheduledStart raw -o - -)" = "$tomorrow"
test "$("$cli" --json task "$t2" | plutil -extract scheduledStart raw -o - -)" = "$yesterday"
test "$("$cli" --json overdue | /usr/bin/python3 -c 'import sys,json; print([x["id"] for x in json.load(sys.stdin)])')" = "[$t2]"
expect_err 2 not_found task 999999

# A14/A15: backup and restore, invalid inputs, and exact outbound key sets.
bdir="$scratch/fresh-db"
mkdir -p "$bdir"
export LOVELIFE_DATA_DIR="$bdir"
protected_id=$("$cli" --json add "最小外发任务" --notes "不应外发的备注" --date "$yesterday" | plutil -extract id raw -o - -)
"$cli" --json review-set day "$yesterday" "保护前复盘" >/dev/null
"$cli" --json number-set week "$yesterday" 资金 0 >/dev/null
bkp=$("$cli" --json backup --to "$scratch/bkdir" | plutil -extract path raw -o - -)
"$cli" --json review-clear day "$yesterday" >/dev/null
"$cli" --json restore --from "$bkp" | plutil -extract status.schemaVersion raw -o - - | grep -qx 2
test "$("$cli" --json review day "$yesterday" | plutil -extract reviewText raw -o - -)" = "保护前复盘"
test "$("$cli" --json numbers week "$yesterday" | plutil -extract 'values.资金' raw -o - -)" = "0"

printf 'garbage bytes' >"$scratch/corrupt.sqlite"
expect_err 4 invalid_backup restore --from "$scratch/corrupt.sqlite"
test "$("$cli" --json review day "$yesterday" | plutil -extract reviewText raw -o - -)" = "保护前复盘"

"$cli" --json range "$yesterday" "$tomorrow" --fields id,title,scheduledStart,scheduledEnd >"$scratch/range.json"
/usr/bin/python3 -c 'import json,sys; a=json.load(open(sys.argv[1])); assert len(a)==1 and a[0]["id"]==int(sys.argv[2]) and all(set(x)=={"id","title","scheduledStart","scheduledEnd"} for x in a)' "$scratch/range.json" "$protected_id"
"$cli" --json overdue --fields id,title,scheduledStart,scheduledEnd >"$scratch/overdue.json"
/usr/bin/python3 -c 'import json,sys; a=json.load(open(sys.argv[1])); assert len(a)==1 and a[0]["id"]==int(sys.argv[2]) and all(set(x)=={"id","title","scheduledStart","scheduledEnd"} for x in a)' "$scratch/overdue.json" "$protected_id"
expect_err 2 usage range "$yesterday" "$tomorrow" --fields id,notes
expect_err 2 usage range "$yesterday" "$tomorrow" --fields id,,title
expect_err 2 usage day "$yesterday" --fields reviewText

printf 'nonempty wal sidecar' >"$bkp-wal"
expect_err 4 invalid_backup restore --from "$bkp"
test "$("$cli" --json review day "$yesterday" | plutil -extract reviewText raw -o - -)" = "保护前复盘"
test "$("$cli" --json task "$protected_id" | plutil -extract notes raw -o - -)" = "不应外发的备注"
