#!/bin/sh
set -eu
set -f
cli="$1"
case "$cli" in /*) ;; *) cli="$(pwd)/$cli" ;; esac
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export LOVELIFE_DATA_DIR="$scratch/data"

expect_err() {
  want_exit="$1"; want_code="$2"; shift 2
  actual=0
  "$cli" --json "$@" >"$scratch/out" 2>"$scratch/err" || actual=$?
  [ "$actual" -eq "$want_exit" ]
  [ ! -s "$scratch/out" ]
  [ "$(plutil -extract error raw -o - "$scratch/err")" = "$want_code" ]
  [ "$(wc -l < "$scratch/err" | tr -d ' ')" = "1" ]
}

task_count() {
  "$cli" --json status | plutil -extract taskCount raw -o - -
}

# 1. Help usage and unchanged release version.
"$cli" --help >"$scratch/help.txt"
grep -F 'delete <id> [<id>...]' "$scratch/help.txt" >/dev/null
test "$("$cli" --json version | plutil -extract version raw -o - -)" = "0.1.0"

# 2. Single-ID backward compatibility: JSON object, exact text line, not_found after.
s1=$("$cli" --json add "单删对象甲" --notes "备注一" --date 2027-06-01)
s1id=$(printf '%s' "$s1" | plutil -extract id raw -o - -)
"$cli" --json delete "$s1id" >"$scratch/s1.json"
/usr/bin/python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert isinstance(d,dict) and d["id"]==int(sys.argv[2]) and d["title"]=="单删对象甲" and d["notes"]=="备注一" and d["scheduledStart"]=="2027-06-01"' "$scratch/s1.json" "$s1id"
expect_err 2 not_found task "$s1id"

s2=$("$cli" --json add "文本单删乙" | plutil -extract id raw -o - -)
txt=$("$cli" delete "$s2" 2>"$scratch/s2.err")
test ! -s "$scratch/s2.err"
test "$txt" = "已删除 #$s2 文本单删乙"

# 3. Multi-ID JSON snapshot array in first-seen input order; non-targets survive.
m1=$("$cli" --json add "批量甲" | plutil -extract id raw -o - -)
m2=$("$cli" --json add "批量乙" | plutil -extract id raw -o - -)
m3=$("$cli" --json add "批量丙" | plutil -extract id raw -o - -)
m4=$("$cli" --json add "批量丁保留" | plutil -extract id raw -o - -)
m5=$("$cli" --json add "批量戊保留" | plutil -extract id raw -o - -)
tc_m_before=$(task_count)
"$cli" --json delete "$m3" "$m1" "$m2" >"$scratch/m.json" 2>"$scratch/m.err"
test ! -s "$scratch/m.err"
/usr/bin/python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); ids=[int(x) for x in sys.argv[2:5]]; assert isinstance(d,list) and [x["id"] for x in d]==ids and [x["title"] for x in d]==["批量丙","批量甲","批量乙"]' "$scratch/m.json" "$m3" "$m1" "$m2"
test "$(task_count)" = "$((tc_m_before - 3))"
for gone in "$m3" "$m1" "$m2"; do expect_err 2 not_found task "$gone"; done
test "$("$cli" --json task "$m4" | plutil -extract title raw -o - -)" = "批量丁保留"
test "$("$cli" --json task "$m5" | plutil -extract title raw -o - -)" = "批量戊保留"

# 4. Multi-ID plain text exact newline-joined lines.
n1=$("$cli" --json add "文本批一" | plutil -extract id raw -o - -)
n2=$("$cli" --json add "文本批二" | plutil -extract id raw -o - -)
n3=$("$cli" --json add "文本批三" | plutil -extract id raw -o - -)
ntxt=$("$cli" delete "$n3" "$n1" "$n2" 2>"$scratch/n.err")
test ! -s "$scratch/n.err"
expected_txt=$(printf '已删除 #%s 文本批三\n已删除 #%s 文本批一\n已删除 #%s 文本批二' "$n3" "$n1" "$n2")
test "$ntxt" = "$expected_txt"

# 5. Duplicate IDs deduplicate to one deletion (array branch for >=2 tokens).
dup=$("$cli" --json add "重复参数项" | plutil -extract id raw -o - -)
tc_dup_before=$(task_count)
"$cli" --json delete "$dup" "$dup" "$dup" >"$scratch/dup.json"
/usr/bin/python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert isinstance(d,list) and len(d)==1 and d[0]["id"]==int(sys.argv[2])' "$scratch/dup.json" "$dup"
test "$(task_count)" = "$((tc_dup_before - 1))"
expect_err 2 not_found task "$dup"

# 6. usage negative matrix: exit 2 usage, empty stdout, DB byte-identical unchanged.
tc_u_before=$(task_count)
list_u_before=$("$cli" --json list)
expect_err 2 usage delete
expect_err 2 usage delete --
expect_err 2 usage delete abc
expect_err 2 usage delete 1.5
expect_err 2 usage delete 99999999999999999999999999
expect_err 2 usage delete -1
expect_err 2 usage delete -- ""
expect_err 2 usage delete 999999 abc
expect_err 2 usage delete 1 --unknown-flag
expect_err 2 usage delete 1 --title 改名
expect_err 2 usage delete 1 --notes x
expect_err 2 usage delete 1 --clear
expect_err 2 usage delete 1 --clear-notes
expect_err 2 usage delete 1 --fields id
test "$(task_count)" = "$tc_u_before"
test "$("$cli" --json list)" = "$list_u_before"

# 7. Strict not_found atomic rollback, including links and mixed existing/missing.
export LOVELIFE_DATA_DIR="$scratch/data-notfound"
rl=$("$cli" --json collection-add --kind list --name "回滚保护清单" | plutil -extract id raw -o - -)
rg=$("$cli" --json add "前置目标根" | plutil -extract id raw -o - -)
rt1=$("$cli" --json add "回滚目标一" --list "$rl" --goal "$rg" --date 2027-06-10 | plutil -extract id raw -o - -)
rt2=$("$cli" --json add "回滚目标二" | plutil -extract id raw -o - -)
surv=$("$cli" --json add "存活关联者" --goal "$rt1" --parent "$rt1" | plutil -extract id raw -o - -)
keep=$("$cli" --json add "完全无关任务" | plutil -extract id raw -o - -)
already_del=$("$cli" --json add "预先删除项" | plutil -extract id raw -o - -)
"$cli" delete "$already_del" >/dev/null

rt1_before=$("$cli" --json task "$rt1")
rt2_before=$("$cli" --json task "$rt2")
surv_before=$("$cli" --json task "$surv")
keep_before=$("$cli" --json task "$keep")
tc_nf=$(task_count)
db_nf="$LOVELIFE_DATA_DIR/LoveLife.sqlite"
events_nf=$(sqlite3 "$db_nf" 'SELECT count(*) FROM task_events')

assert_nf_unchanged() {
  test "$("$cli" --json task "$rt1")" = "$rt1_before"
  test "$("$cli" --json task "$rt2")" = "$rt2_before"
  test "$("$cli" --json task "$surv")" = "$surv_before"
  test "$("$cli" --json task "$keep")" = "$keep_before"
  test "$(task_count)" = "$tc_nf"
  test "$(sqlite3 "$db_nf" 'SELECT count(*) FROM task_events')" = "$events_nf"
}

expect_err 2 not_found delete 999999
assert_nf_unchanged
expect_err 2 not_found delete 0
assert_nf_unchanged
expect_err 2 not_found delete 999991 999992
assert_nf_unchanged
expect_err 2 not_found delete -- -1
assert_nf_unchanged
expect_err 2 not_found delete "$rt2" 999999
assert_nf_unchanged
expect_err 2 not_found delete 999999 "$rt1"
assert_nf_unchanged
expect_err 2 not_found delete "$rt1" 0
assert_nf_unchanged
expect_err 2 not_found delete "$rt1" "$already_del"
assert_nf_unchanged
expect_err 2 not_found delete "$surv" "$rt1" 999999
assert_nf_unchanged

# 8. Batch unlink, revision/event order, non-cascade, non-interference, integrity.
export LOVELIFE_DATA_DIR="$scratch/data-links"
list_l=$("$cli" --json collection-add --kind list --name "批量清单" | plutil -extract id raw -o - -)
g1=$("$cli" --json add "周目标G1" | plutil -extract id raw -o - -)
p1=$("$cli" --json add "父任务P1" | plutil -extract id raw -o - -)
inbatch=$("$cli" --json add "批内子任务同删" --goal "$g1" --parent "$p1" --list "$list_l" | plutil -extract id raw -o - -)
xboth=$("$cli" --json add "存活双关联X" --goal "$g1" --parent "$p1" --list "$list_l" | plutil -extract id raw -o - -)
ogoal=$("$cli" --json add "仅目标行动" --goal "$g1" | plutil -extract id raw -o - -)
osub=$("$cli" --json add "仅父子任务" --parent "$p1" | plutil -extract id raw -o - -)
unrel=$("$cli" --json add "无关保留项" --list "$list_l" | plutil -extract id raw -o - -)

"$cli" --json review-set week 2027-06-07 "保留周复盘" >/dev/null
"$cli" --json number-set week 2027-06-07 score 12.5 >/dev/null
"$cli" --json number-set week 2027-06-07 zero 0 >/dev/null
rv_before=$("$cli" --json review week 2027-06-07)
num_before=$("$cli" --json numbers week 2027-06-07)
col_before=$("$cli" --json collections --all)
list_before_l=$("$cli" --json list-tasks "$list_l")

"$cli" --json delete "$g1" "$p1" "$inbatch" >"$scratch/links-del.json"
/usr/bin/python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); ids=[int(x) for x in sys.argv[2:5]]; assert isinstance(d,list) and [x["id"] for x in d]==ids' "$scratch/links-del.json" "$g1" "$p1" "$inbatch"

for gone in "$g1" "$p1" "$inbatch"; do
  expect_err 2 not_found task "$gone"
done
test "$("$cli" --json task "$unrel" | plutil -extract title raw -o - -)" = "无关保留项"

"$cli" --json task "$xboth" >"$scratch/xboth.json"
"$cli" --json history "$xboth" >"$scratch/xboth-h.json"
/usr/bin/python3 -c 'import json,sys
t=json.load(open(sys.argv[1])); h=json.load(open(sys.argv[2]))
assert t.get("weekGoalID") is None and t.get("parentTaskID") is None
assert len(h) >= 2
tail=h[-2:]
assert [e["kind"] for e in tail]==["goal_changed","parent_changed"]
assert tail[0]["oldValue"]==sys.argv[3] and tail[1]["oldValue"]==sys.argv[4]
assert all(e.get("newValue") is None and e["occurredAt"]==tail[0]["occurredAt"] for e in tail)' "$scratch/xboth.json" "$scratch/xboth-h.json" "$g1" "$p1"

"$cli" --json task "$ogoal" >"$scratch/og.json"
"$cli" --json history "$ogoal" >"$scratch/ogh.json"
/usr/bin/python3 -c 'import json,sys; t=json.load(open(sys.argv[1])); h=json.load(open(sys.argv[2])); assert t.get("weekGoalID") is None and h[-1]["kind"]=="goal_changed" and h[-1]["oldValue"]==sys.argv[3] and h[-1].get("newValue") is None' "$scratch/og.json" "$scratch/ogh.json" "$g1"

"$cli" --json task "$osub" >"$scratch/os.json"
"$cli" --json history "$osub" >"$scratch/osh.json"
/usr/bin/python3 -c 'import json,sys; t=json.load(open(sys.argv[1])); h=json.load(open(sys.argv[2])); assert t.get("parentTaskID") is None and h[-1]["kind"]=="parent_changed" and h[-1]["oldValue"]==sys.argv[3] and h[-1].get("newValue") is None' "$scratch/os.json" "$scratch/osh.json" "$p1"

test "$("$cli" --json review week 2027-06-07)" = "$rv_before"
test "$("$cli" --json numbers week 2027-06-07)" = "$num_before"
test "$("$cli" --json collections --all)" = "$col_before"
list_after_l=$("$cli" --json list-tasks "$list_l")
/usr/bin/python3 -c 'import json,sys; a=json.loads(sys.argv[1]); ids=sorted(x["id"] for x in a); assert ids==sorted([int(sys.argv[2]),int(sys.argv[3])]) and all(x["id"]!=int(sys.argv[4]) for x in a)' "$list_after_l" "$xboth" "$unrel" "$inbatch"
db_links="$LOVELIFE_DATA_DIR/LoveLife.sqlite"
test "$(sqlite3 "$db_links" 'PRAGMA integrity_check')" = "ok"
test -z "$(sqlite3 "$db_links" 'PRAGMA foreign_key_check')"
test "$(sqlite3 "$db_links" 'PRAGMA user_version')" = "2"
test "$(sqlite3 "$db_links" "SELECT count(*) FROM task_events WHERE task_id IN ($g1,$p1,$inbatch)")" = "0"

# 9. Manual backup prefix and restore unchanged; CLI delete does not create desktop auto-backup dir.
bdir="$scratch/manual-bkp"
bpath=$("$cli" --json backup --to "$bdir" | plutil -extract path raw -o - -)
bname=$(basename "$bpath")
case "$bname" in
  LoveLife-AutoDelete-*) exit 1 ;;
  LoveLife-*.sqlite) ;;
  *) exit 1 ;;
esac
test ! -e "$LOVELIFE_DATA_DIR/Backups/AutoDelete"
"$cli" --json restore --from "$bpath" | plutil -extract status.schemaVersion raw -o - - | grep -qx 2

# 10. 120 explicit IDs one-shot batch restores initial status.taskCount and exact baseline list.
export LOVELIFE_DATA_DIR="$scratch/data-large"
"$cli" --json add "日常保留基线甲" >/dev/null
"$cli" --json add "日常保留基线乙" >/dev/null
initial_count=$(task_count)
base_list=$("$cli" --json list)
ids=""
i=1
while [ "$i" -le 120 ]; do
  nid=$("$cli" --json add "虚构批量清理 $i" | plutil -extract id raw -o - -)
  ids="$ids $nid"
  i=$((i + 1))
done
test "$(task_count)" = "$((initial_count + 120))"
"$cli" --json delete $ids >"$scratch/large.json"
/usr/bin/python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); want=sorted(int(x) for x in sys.argv[2:]); assert isinstance(d,list) and sorted(x["id"] for x in d)==want and len(d)==len(want)==120' "$scratch/large.json" $ids
test "$(task_count)" = "$initial_count"
test "$("$cli" --json list)" = "$base_list"
db_large="$LOVELIFE_DATA_DIR/LoveLife.sqlite"
test "$(sqlite3 "$db_large" 'PRAGMA integrity_check')" = "ok"
test -z "$(sqlite3 "$db_large" 'PRAGMA foreign_key_check')"

echo "LL #23 batch delete CLI checks passed."
