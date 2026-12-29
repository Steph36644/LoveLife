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

test "$("$cli" --json collections)" = '[]'
root=$("$cli" --json collection-add --kind folder --name 工作与职业 | plutil -extract id raw -o - -)
sub=$("$cli" --json collection-add --kind folder --name 手作 --parent "$root" | plutil -extract id raw -o - -)
lst=$("$cli" --json collection-add --kind list --name 手作清单 --parent "$sub" | plutil -extract id raw -o - -)
expect_err 2 collection_cycle collection-move "$root" --parent "$sub"
expect_err 2 invalid_name collection-add --kind list --name '   '
expect_err 2 usage collection-add --kind project --name 项目
expect_err 2 usage collection-move "$root"
expect_err 2 usage collection-move "$root" --parent "$sub" --root
expect_err 2 usage collection-move "$root" --parent not-an-id
expect_err 2 not_found collection-rename 999999 --name 不存在

test "$("$cli" --json collection-rename "$lst" --name 纸艺清单 | plutil -extract name raw -o - -)" = '纸艺清单'
test "$("$cli" --json collection-move "$sub" --root | /usr/bin/python3 -c 'import sys,json; print(json.load(sys.stdin).get("parentID", "root"))')" = root
test "$("$cli" --json collection-move "$sub" --parent "$root" | plutil -extract parentID raw -o - -)" = "$root"

t=$("$cli" --json add "纸船" | plutil -extract id raw -o - -)
t2=$("$cli" --json add "纸船" | plutil -extract id raw -o - -)
test "$t" != "$t2"
"$cli" --json set-list "$t" "$lst" | plutil -extract listID raw -o - - | grep -qx "$lst"
inbox_count() { "$cli" --json inbox | /usr/bin/python3 -c 'import sys,json; print(len(json.load(sys.stdin)))'; }
test "$(inbox_count)" = "1"
test "$("$cli" --json list-tasks "$lst" | /usr/bin/python3 -c 'import sys,json; a=json.load(sys.stdin); print(len(a), a[0]["id"])')" = "1 $t"
"$cli" --json collection-archive "$lst" | plutil -extract archived raw -o - - | grep -qx true
test "$("$cli" --json collections)" != "$("$cli" --json collections --all)"
test "$("$cli" --json list-tasks "$lst" | /usr/bin/python3 -c 'import sys,json; a=json.load(sys.stdin); print(len(a), a[0]["id"])')" = "1 $t"
expect_err 2 invalid_list set-list "$t2" "$lst"
expect_err 2 invalid_list list-tasks "$root"
"$cli" --json collection-unarchive "$lst" | plutil -extract archived raw -o - - | grep -qx false
"$cli" collection-unarchive "$lst" | grep -q '已恢复'
"$cli" --json set-inbox "$t"
test "$(inbox_count)" = "2"
expect_err 2 usage inbox --all
expect_err 2 usage set-inbox "$t" --root
