#!/usr/bin/env bash
# shellcheck disable=SC2015 # ok/no never fail
# Tests tools/record-attachment-event (#3147): its lines are read
# back by tools/list-inbound-attachments; bad input writes nothing.
set -u
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export PAIN_STATE_DIR="$T/state"
unset PAIN_INBOUND_FILE PAIN_OPENED_FILE
R=tools/record-attachment-event
fail=0
ok() { echo "PASS: $1"; }
no() { echo "FAIL: $1"; fail=1; }
$R inbound m1 100 a.pdf b.txt && ok "inbound m1" || no "inbound m1"
$R inbound m2 200 c.png && ok "inbound m2" || no "inbound m2"
$R opened m1 a.pdf && ok "opened m1" || no "opened m1"
$R opened m2 c.png && ok "opened m2" || no "opened m2"
out=$(tools/list-inbound-attachments) || no "reader exit"
python3 -I - "$out" <<'PY' && ok "reader parses both files, appended" || no "reader output: $out"
import json, sys
d = json.loads(sys.argv[1])
assert d["messages"] == [
    {"id": "m1", "ts": 100, "attachments": ["a.pdf", "b.txt"]},
    {"id": "m2", "ts": 200, "attachments": ["c.png"]}], d
assert d["opened"] == [
    {"message": "m1", "attachment": "a.pdf"},
    {"message": "m2", "attachment": "c.png"}], d
PY
before=$(cat "$T"/state/*.jsonl | md5sum)
chk() { # $1 label, rest: args; expect exit 2, 1 stderr line
  local l=$1; shift
  $R "$@" 2>"$T/err"; rc=$?
  [ "$rc" = 2 ] && [ "$(wc -l <"$T/err")" = 1 ] &&
    ok "$l exits 2" || no "$l rc=$rc"
}
chk "bad TS" inbound m3 12a x.pdf
chk "ID newline" inbound $'m\n3' 300 x.pdf
chk "NAME ctrl" opened m3 $'x\t.pdf'
chk "no args"
[ "$(cat "$T"/state/*.jsonl | md5sum)" = "$before" ] &&
  ok "bad input wrote nothing" || no "bad input wrote"
export PAIN_INBOUND_FILE="$T/new/dir/in.jsonl"
$R inbound m9 9 z && grep -q '"m9"' "$PAIN_INBOUND_FILE" &&
  ok "env override, dir created" || no "env override"
exit $fail
