#!/usr/bin/env bash
# Tests tools/audit-manager-role (#482) with a fake board command
# (env BOARD) and a fake flag log (env FLAGS). No network.
# Usage: bash tests/test_audit_manager_role.sh
# shellcheck disable=SC2016,SC2034
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
A=${AUDIT:-$ROOT/tools/audit-manager-role}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
# fake board: prints $T/cards.json for "cards-json"
cat > "$T/board" <<STUB
#!/bin/sh
[ "\$1" = cards-json ] && cat "$T/cards.json"
STUB
chmod +x "$T/board"
export BOARD=$T/board FLAGS=$T/flags.jsonl
run() { echo "$1" > "$T/cards.json"; out=$(python3 -I "$A" 2>&1); rc=$?; }
: > "$FLAGS"
card() { # N STATUS LABELS-JSON AGENT-JSON UPDATED
  echo "{\"number\":$1,\"status\":\"$2\",\"state\":\"OPEN\",\"labels\":$3,\"agent\":$4,\"updated\":\"$5\"}"; }
OLD=2026-01-01T00:00:00Z

run "[$(card 1 Queued '["worker-ok"]' '"claude3"' $OLD),$(card 2 Queued '["blocked"]' '"claude"' $OLD),$(card 3 Queued '[]' '"claude"' $OLD),$(card 4 Now '[]' null $OLD)]"
check "clean board: ok, exit 0" '[ $rc = 0 ] && [ "$out" = "ok: 4 cards checked" ]'

run "[$(card 5 Queued '["worker-ok"]' null $OLD)]"
check "waiting worker-ok card, no agent: no FAIL" '[ $rc = 0 ]'

run "[$(card 10 Queued '[]' null $OLD)]"
check "untriaged card: one FAIL line" '[ $rc = 1 ] && [ "$(echo "$out" | grep -c "^FAIL #10:")" = 1 ] && echo "$out" | grep -q "(gate)"'

run "[$(card 6 Queued '["P1"]' '"claude3"' $OLD)]"
check "Queued card without worker-ok/blocked/claude" '[ $rc = 1 ] && echo "$out" | grep -q "^FAIL #6: .*(gate)"'

echo '{"t":1800000000,"card":7,"kind":"flag"}' > "$FLAGS"
run "[$(card 7 Queued '["worker-ok"]' '"claude3"' 2026-01-01T00:00:00Z)]"
check "flagged card keeps worker-ok" '[ $rc = 1 ] && echo "$out" | grep -q "^FAIL #7: worker label kept.*flag"'

run "[$(card 7 Queued '["worker-ok"]' '"claude3"' 2030-01-01T00:00:00Z)]"
check "worker-ok re-added after the flag: ok" '[ $rc = 0 ]'

echo '{"t":1800000000,"card":8,"kind":"done"}' > "$FLAGS"
run "[$(card 8 Queued '["worker-ok"]' '"claude3"' $OLD)]"
check "DONE ALREADY row is not a failure" '[ $rc = 0 ]'

echo '{"t":1,"card":9,"kind":"flag"}
{"t":1800000000,"card":9,"kind":"user"}' > "$FLAGS"
run "[$(card 9 Queued '["worker-ok"]' '"claude3"' $OLD)]"
check "last row per card counts (user)" '[ $rc = 1 ] && echo "$out" | grep -q "result user"'

export BOARD=$T/missing
run "[]"
check "unreadable board: exit 2, message" '[ $rc = 2 ] && echo "$out" | grep -q "cannot read"'
export BOARD=$T/board
: > "$FLAGS"

# mutations: each rule off must fail a test
if [ -z "${MUTANT:-}" ]; then
  mut() { # NAME SED-EXPR
    sed "$2" "$A" > "$T/mut.py"
    if AUDIT=$T/mut.py MUTANT=1 bash "$0" >/dev/null 2>&1; then
      out="$1 survived"; check "mutation caught: $1" false
    else check "mutation caught: $1" true; fi; }
  mut "gate rule" 's/if not (WORKER in labels/if False and not (WORKER in labels/'
  mut "rule 1 back" 's/^\( *\)if not (WORKER in labels/\1if not owner: fails.append(f"FAIL #{n}: no owner")\n&/'
  mut "flag rule" 's/and epoch(c.get("updated")) <= fl.get("t", 0)/and False/'
  mut "done rows count" 's/fl.get("kind") != "done"/True/'
fi
echo "$pass passed, $fail failed"
[ $fail = 0 ]
