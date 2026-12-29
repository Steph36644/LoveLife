#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export LOVELIFE_DATA_DIR="$scratch/test sandbox"

swift build
swift test
cli="$(swift build --show-bin-path)/lovelife"

expect_error() {
    expected_exit=$1
    expected_code=$2
    shift 2
    actual=0
    "$cli" --json "$@" >"$scratch/out" 2>"$scratch/err" || actual=$?
    test "$actual" -eq "$expected_exit"
    test ! -s "$scratch/out"
    test "$(plutil -extract error raw -o - "$scratch/err")" = "$expected_code"
}

"$cli" --help | grep -q 'lovelife'
"$cli" --version | grep -q '^lovelife '
"$cli" version --json | plutil -extract version raw -o - - | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'
expect_error 2 usage unknown
expect_error 2 usage add
expect_error 2 usage add --unknown
expect_error 2 invalid_title add '   '
test ! -e "$LOVELIFE_DATA_DIR"

test "$("$cli" --json list)" = '[]'
task=$("$cli" add "测试用纸风车" --json)
test "$(printf '%s' "$task" | plutil -extract title raw -o - -)" = '测试用纸风车'
test "$("$cli" --json list)" = "[$task]"
"$cli" --json add -- '--json' | plutil -extract title raw -o - - | grep -qx -- '--json'
test "$("$cli" status --json)" = '{"schemaVersion":2,"taskCount":2}'
db="$LOVELIFE_DATA_DIR/LoveLife.sqlite"
test "$(sqlite3 "$db" 'PRAGMA integrity_check')" = ok
sqlite3 "$db" 'PRAGMA user_version = 9999'
expect_error 4 incompatible_database status
export LOVELIFE_DATA_DIR="$db"
expect_error 3 storage_unavailable list
export LOVELIFE_DATA_DIR=relative
expect_error 2 invalid_directory add '不可写入'
for script in Scripts/check.d/*.sh; do
    [ -e "$script" ] || continue
    sh "$script" "$cli"
done
echo "CLI JSON, persistence, integrity and exit codes passed."
git diff --check
git diff --cached --check
