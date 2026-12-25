#!/bin/bash
# Tests for the master-log lines of check-token-inventory.py (#2922).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
H=$T/home; mkdir -p "$H/.ssh"
printf '#!/bin/sh\nexit 3\n' > "$T/bad"; chmod +x "$T/bad"
SECRET=sk-SECRETVALUE-123
printf '%s' "$SECRET" > "$H/.ssh/id_test"; chmod 600 "$H/.ssh/id_test"
export HOME=$H NOW=2026-12-09 STATE_DIR=$T/st SCAN_ROOTS=.ssh
export TOKEN_INVENTORY=$T/inv.md MASTER_LOG_DIR=$T/ml MASTER_LOG_JOURNAL=0
L=$T/ml/master.jsonl
inv() { printf '| name | kind | path | check | expires |\n|---|---|---|---|---|\n| key | cred | ~/.ssh/id_test | none | %s |\n' "$1" > "$T/inv.md"; }
run() { unset MASTER_LOG_CMD; [ -n "${1:-}" ] && export MASTER_LOG_CMD=$1
  python3 -I "$D/check-token-inventory.py" >/dev/null; }
inv 2027-06-01; run; rc=$?
chk "clean: exit 0, no line" '[ $rc = 0 ] && [ ! -s "$L" ]'
inv 2026-12-15; run; rc=$?
chk "expiring: exit 1, one line" '[ $rc = 1 ] && [ "$(wc -l < "$L")" = 1 ]'
chk "line is part tokens, kind token.expiring, level 2" 'grep -q "\"tokens\"" "$L" && grep -q token.expiring "$L" && grep -Eq "\"(level|lvl)\": ?2" "$L"'
chk "no secret text in the line" '! grep -q "$SECRET" "$L"'
inv 2026-12-15; rm -f "$L"; run "$T/bad"; rc=$?
chk "failing writer: exit still 1" '[ $rc = 1 ]'
run "$T/missing"; rc=$?
chk "missing writer: exit still 1" '[ $rc = 1 ]'
inv 2027-06-01; run "$T/bad"; rc=$?
chk "clean + failing writer: exit 0" '[ $rc = 0 ]'
printf '| x | weird | - | none | never |\n' >> "$T/inv.md"; rm -f "$L"; run
chk "other problem: level 1 token.unknown" 'grep -q token.unknown "$L" && ! grep -q token.expiring "$L"'
exit $fail
