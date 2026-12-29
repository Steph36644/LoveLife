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
test "$("$cli" --json status)" = '{"schemaVersion":2,"taskCount":0}'
test "$("$cli" --json version)" = '{"version":"0.1.0"}'
"$cli" --help | grep -q 'lovelife range 2027-02-01 2027-02-07 --fields id,title,scheduledStart'
test "$("$cli" add "纸船" --json | plutil -extract position raw -o - -)" = "1"
"$cli" --json add -- --json | plutil -extract title raw -o - - | grep -qx -- '--json'
expect_err 2 usage add --unknown --json
expect_err 2 usage --unknown-command
expect_err 2 usage list --fields id
