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

a=$("$cli" --json add "昨日甲" --date 2027-01-31)
aid=$(printf '%s' "$a" | plutil -extract id raw -o - -)
b=$("$cli" --json add "昨日乙" --date 2027-01-31)
bid=$(printf '%s' "$b" | plutil -extract id raw -o - -)

printf '{"operations":[{"op":"reschedule","taskID":%s}]}' "$aid" >"$scratch/missing.json"
expect_err 2 invalid_batch batch --file "$scratch/missing.json"
expect_err 2 invalid_batch batch --file "$scratch/no-such-file.json"
expect_err 2 usage batch
expect_err 2 usage batch --file "$scratch/missing.json" --stdin
test "$("$cli" --json task "$aid" | plutil -extract scheduledStart raw -o - -)" = "2027-01-31"

cat >"$scratch/dry.json" <<EOF
{"dryRun":true,"operations":[{"op":"reschedule","taskID":$aid,"start":"2027-02-03","expectedRevision":1}]}
EOF
dry_out=$("$cli" --json batch --file "$scratch/dry.json")
printf '%s' "$dry_out" | /usr/bin/python3 -c 'import sys,json; d=json.load(sys.stdin); assert d["committed"] is False and d["dryRun"] is True and d["results"][0]["status"]=="planned"'
test "$("$cli" --json task "$aid" | plutil -extract scheduledStart raw -o - -)" = "2027-01-31"

cat >"$scratch/part.json" <<EOF
{"mode":"bestEffort","operations":[{"op":"reschedule","taskID":$aid,"start":"2027-02-03"},{"op":"reschedule","taskID":999999,"start":"2027-02-03"}]}
EOF
part_out=$("$cli" --json batch --file "$scratch/part.json")
printf '%s' "$part_out" | /usr/bin/python3 -c 'import sys,json; d=json.load(sys.stdin); s=[r["status"] for r in d["results"]]; assert s == ["applied","failed"] and d["results"][1]["code"]=="not_found"'
test "$("$cli" --json task "$aid" | plutil -extract scheduledStart raw -o - -)" = "2027-02-03"
test "$("$cli" --json task "$bid" | plutil -extract scheduledStart raw -o - -)" = "2027-01-31"

printf '{"mode":"atomic","operations":[{"op":"reschedule","taskID":%s,"start":"2027-02-05"},{"op":"reschedule","taskID":999999,"start":"2027-02-05"}]}' "$bid" | "$cli" --json batch --stdin >"$scratch/atomic.json"
/usr/bin/python3 -c 'import json; d=json.load(open("'"$scratch/atomic.json"'")); assert d["committed"] is False'
test "$("$cli" --json task "$bid" | plutil -extract scheduledStart raw -o - -)" = "2027-01-31"

# --- Cycle 6d: backup / restore CLI ---
bdir="$scratch/backups"
mkdir -p "$bdir"
"$cli" --json collection-add --kind list --name "周计划清单" >/dev/null
gw=$("$cli" --json add "周目标备份" --week 2027-02-01 | plutil -extract id raw -o - -)
"$cli" --json add "行动备份" --date 2027-02-01 --goal "$gw" >/dev/null
"$cli" --json review-set week 2027-02-01 "备份时复盘" >/dev/null
"$cli" --json number-set week 2027-02-01 资金 0 >/dev/null

expect_err 2 invalid_directory backup --to relative/dir

bk=$("$cli" --json backup --to "$bdir")
bkfile=$(printf '%s' "$bk" | plutil -extract path raw -o - -)
bkname=$(printf '%s' "$bk" | plutil -extract fileName raw -o - -)
test -f "$bkfile"
test "$(basename "$bkfile")" = "$bkname"

"$cli" --json review-clear week 2027-02-01 >/dev/null
"$cli" --json number-clear week 2027-02-01 资金 >/dev/null
"$cli" --json reschedule "$aid" --date 2027-02-09 >/dev/null

res=$("$cli" --json restore --from "$bkfile")
printf '%s' "$res" | plutil -extract status.schemaVersion raw -o - - | grep -qx 2
test "$("$cli" --json review week 2027-02-01 | plutil -extract reviewText raw -o - -)" = "备份时复盘"
test "$("$cli" --json numbers week 2027-02-01)" = '{"periodKey":"2027-02-01","periodType":"week","values":{"资金":0}}'
test "$("$cli" --json task "$aid" | plutil -extract scheduledStart raw -o - -)" = "2027-02-03"

bad1="$scratch/bad-text.sqlite"
printf 'this is not a sqlite database at all\n' >"$bad1"
expect_err 4 invalid_backup restore --from "$bad1"

bad2="$scratch/bad-future.sqlite"
cp "$bkfile" "$bad2"
sqlite3 "$bad2" "PRAGMA journal_mode = DELETE; PRAGMA user_version = 9999;"
test "$(sqlite3 "$bad2" 'PRAGMA user_version;')" = "9999"
expect_err 4 invalid_backup restore --from "$bad2"
test "$("$cli" --json review week 2027-02-01 | plutil -extract reviewText raw -o - -)" = "备份时复盘"
test "$("$cli" --json task "$aid" | plutil -extract scheduledStart raw -o - -)" = "2027-02-03"

before_list=$("$cli" --json list)
bad3="$scratch/bad-v2-missing-columns.sqlite"
sqlite3 "$bad3" "PRAGMA application_id = 1280724038; PRAGMA user_version = 2; CREATE TABLE tasks(id INTEGER PRIMARY KEY); INSERT INTO tasks VALUES (42);"
expect_err 4 invalid_backup restore --from "$bad3"
test "$("$cli" --json list)" = "$before_list"
test "$("$cli" --json review week 2027-02-01 | plutil -extract reviewText raw -o - -)" = "备份时复盘"
test "$("$cli" --json numbers week 2027-02-01)" = '{"periodKey":"2027-02-01","periodType":"week","values":{"资金":0}}'
