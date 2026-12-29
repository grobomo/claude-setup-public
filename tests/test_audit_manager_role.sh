#!/usr/bin/env bash
# Tests tools/audit-manager-role (#482) with a fake board command
# (env BOARD) and a fake flag log (env FLAGS). No network.
# Hermetic (#4097): HOME and XDG_* point into the temp dir, so no
# default path reaches this host's real state; a last check traces
# every path the tool opens (python audit hook) and fails on one
# under the real HOME outside the repo.
# Usage: bash tests/test_audit_manager_role.sh
# shellcheck disable=SC2016,SC2034
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
A=${AUDIT:-$ROOT/tools/audit-manager-role}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
REALHOME=${HOME:-/nonexistent}
mkdir -p "$T/home"
export HOME=$T/home XDG_STATE_HOME=$T/state XDG_CONFIG_HOME=$T/config XDG_CACHE_HOME=$T/cache XDG_DATA_HOME=$T/data
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
# fake board: prints $T/cards.json for "cards-json"
cat > "$T/board" <<STUB
#!/bin/sh
[ "\$1" = cards-json ] && cat "$T/cards.json"
STUB
chmod +x "$T/board"
# fake open-issue list (#617): prints $T/issues.json; none open by default
echo '[]' > "$T/issues.json"
export BOARD=$T/board FLAGS=$T/flags.jsonl ISSUES="cat $T/issues.json" MANAGER_DUTIES_LOG=$T/duties0.jsonl REFUSALS_LOG=$T/refusals0.jsonl REVIEW_DIR=$T/rv0
run() { echo "$1" > "$T/cards.json"; out=$(python3 -I "$A" 2>&1); rc=$?; }
: > "$FLAGS"
card() { # N STATUS LABELS-JSON AGENT-JSON UPDATED
  echo "{\"number\":$1,\"status\":\"$2\",\"state\":\"OPEN\",\"labels\":$3,\"agent\":$4,\"updated\":\"$5\"}"; }
OLD=2026-01-01T00:00:00Z

run "[$(card 1 Queued '["worker-ok"]' '"claude3"' $OLD),$(card 2 Queued '["blocked"]' '"claude"' $OLD),$(card 3 Queued '["manager"]' '"claude"' $OLD),$(card 4 Now '[]' null $OLD)]"
check "clean board: ok, exit 0" '[ $rc = 0 ] && [ "$out" = "ok: 4 cards checked" ]'

run "[$(card 5 Queued '[]' null $OLD),$(card 6 Queued '["P1"]' '"claude3"' $OLD)]"
check "#838 unlabelled Queued cards are worker cards: no FAIL" '[ $rc = 0 ]'

run "[$(card 10 Queued '[]' '"claude"' $OLD)]"
check "#838 manager's Queued card without manager label: one FAIL" '[ $rc = 1 ] && [ "$(echo "$out" | grep -c "^FAIL #10:")" = 1 ] && echo "$out" | grep -q "no manager label"'

run "[$(card 11 Now '[]' '"claude"' $OLD)]"
check "#838 manager's card in Now: no FAIL (router reads Queued only)" '[ $rc = 0 ]'

echo '{"t":1800000000,"card":7,"kind":"flag"}' > "$FLAGS"
run "[$(card 7 Queued '["worker-ok"]' '"claude3"' 2026-01-01T00:00:00Z)]"
check "flagged card still routable (no manager label)" '[ $rc = 1 ] && echo "$out" | grep -q "^FAIL #7: still routable.*flag"'

run "[$(card 7 Queued '["manager"]' '"claude3"' $OLD)]"
check "#838 flagged card given back (manager label): ok" '[ $rc = 0 ]'

run "[$(card 7 Queued '[]' '"claude3"' 2030-01-01T00:00:00Z)]"
check "touched after the flag (re-queued for workers): ok" '[ $rc = 0 ]'

c7=$(card 7 Queued '[]' null $OLD); run "[${c7/OPEN/CLOSED}]"
check "#838 closed flagged card: ok" '[ $rc = 0 ]'

echo '{"t":1800000000,"card":8,"kind":"done"}' > "$FLAGS"
run "[$(card 8 Queued '["worker-ok"]' '"claude3"' $OLD)]"
check "DONE ALREADY row is not a failure" '[ $rc = 0 ]'

echo '{"t":1800000000,"card":8,"kind":"retested"}' > "$FLAGS"
run "[$(card 8 Queued '["worker-ok"]' '"claude3"' $OLD)]"
check "#3886 retested row (retest relabelled it) is not a failure" '[ $rc = 0 ]'

echo '{"t":1,"card":9,"kind":"flag"}
{"t":1800000000,"card":9,"kind":"user"}' > "$FLAGS"
run "[$(card 9 Queued '["worker-ok"]' '"claude3"' $OLD)]"
check "last row per card counts (user)" '[ $rc = 1 ] && echo "$out" | grep -q "result user"'

export BOARD=$T/missing
run "[]"
check "unreadable board: exit 2, message" '[ $rc = 2 ] && echo "$out" | grep -q "cannot read"'
export BOARD=$T/board
: > "$FLAGS"

# rule 3 (#617): open issues must be on the board
echo '[{"number":1},{"number":44}]' > "$T/issues.json"
run "[$(card 1 Now '[]' null $OLD)]"
check "open issue off the board: FAIL names it" '[ $rc = 1 ] && [ "$out" = "FAIL #44: open issue not on the board (board adopt 44)" ]'
echo '[{"number":1},{"number":2}]' > "$T/issues.json"
run "[$(card 1 Now '[]' null $OLD),$(card 2 Done '[]' null $OLD)]"
check "all open issues on the board: ok" '[ $rc = 0 ] && [ "$out" = "ok: 2 cards checked" ]'
# #2653: login-alert issues are log issues, not cards (real board reader)
printf 'REPO=o/r\n' > "$T/lb.env"
printf 'ALERT_REPO=o/r\nALERT_ISSUE=44\n' > "$T/vpn.env"
printf 'ALERT_REPO=other/x\nALERT_ISSUE=1\n' > "$T/ssh.env"
cat > "$T/board2" <<STUB
#!/bin/sh
[ "\$1" = cards-json ] && cat "$T/cards.json"
[ "\$1" = log-issues ] || exit 0
exec env BOARD_CONFIG=$T/lb.env ALERT_ENVS=$T/vpn.env:$T/ssh.env REFLECT_ENV=$T/none python3 -I $ROOT/tools/board log-issues
STUB
chmod +x "$T/board2"
echo '[{"number":1},{"number":44}]' > "$T/issues.json"
BOARD=$T/board2 run "[$(card 1 Now '[]' null $OLD)]"
check "#2653 alert issue in the board repo: no FAIL #44" '[ $rc = 0 ] && ! echo "$out" | grep -q "FAIL #44"'
printf 'ALERT_REPO=other/x\nALERT_ISSUE=44\n' > "$T/vpn.env"
BOARD=$T/board2 run "[$(card 1 Now '[]' null $OLD)]"
check "#2653 alert issue in another repo: FAIL #44" '[ $rc = 1 ] && echo "$out" | grep -q "^FAIL #44"'
echo '[]' > "$T/issues.json"
export ISSUES=false
run "[]"
check "unreadable issue list: exit 2, message" '[ $rc = 2 ] && echo "$out" | grep -q "cannot read open issues"'
mkdir "$T/cfg"; printf 'X=1\nREPO=o/r\n' > "$T/cfg/board.env"
printf '#!/bin/sh\necho "$*" > %s/ghargs; echo "[]"\n' "$T" > "$T/gh"; chmod +x "$T/gh"
unset ISSUES
BOARD_CONFIG=$T/cfg/board.env GH=$T/gh run "[]"
check "default: gh issue list on the config REPO" '[ $rc = 0 ] && grep -q -- "issue list -R o/r --state open" "$T/ghargs"'
export ISSUES="cat $T/issues.json"
echo '[]' > "$T/issues.json"

# mutations: each rule off must fail a test
# #1134: weekly duty section from the ledger (tools/duty-ledger), report only
NOWE=$(date +%s)
printf '{"t": %s, "duty": 1}\n{"t": %s, "duty": 1}\n{"t": %s, "duty": 3}\n{"t": %s, "duty": 1}\n' \
  $((NOWE-3600)) $((NOWE-7200)) $((NOWE-3600)) $((NOWE-9*86400)) > "$T/duties.jsonl"
export MANAGER_DUTIES_LOG=$T/duties.jsonl
run "[$(card 4 Now '[]' null $OLD)]"
check "#1134 weekly section follows the ok line" '[ $rc = 0 ] && [ "$(echo "$out" | sed -n 1p)" = "ok: 1 cards checked" ] && echo "$out" | sed -n 2p | grep -q "3 manager calls (last week 1, +2)"'
check "#1134 weekly section: duty 1 first with its change" 'echo "$out" | sed -n 3p | grep -q "duty 1 (.*): 2 (last week 1, +1)"'
run "[$(card 10 Queued '[]' '"claude"' $OLD)]"
check "#1134 a FAIL keeps exit 1 with the section after it" '[ $rc = 1 ] && echo "$out" | grep -q "^FAIL #10" && echo "$out" | grep -q "^duties this week"'
export MANAGER_DUTIES_LOG=$T/none.jsonl
run "[$(card 4 Now '[]' null $OLD)]"
check "#1134 no ledger rows: no section" '[ "$out" = "ok: 1 cards checked" ]'
export MANAGER_DUTIES_LOG=$T/duties0.jsonl

# ---- #1137: weekly refusal causes ----
NOW=$(date +%s)
row() { echo "{\"t\":$1,\"pr\":$2,\"head\":\"$3\",\"check\":\"$4\",\"why\":\"x\"}"; }
mkdir -p "$T/rv"
export REVIEW_DIR=$T/rv REFUSALS_LOG=$T/refusals.jsonl
{ row $((NOW-100)) 1 aaa "empty or too long fix"
  row $((NOW-200)) 2 bbb "empty or too long fix"
  row $((NOW-300)) 3 ccc "changes with no fix"
  row $((NOW-400)) 4 ddd "secret or home-path shape"
  row $((NOW-500)) 5 eee "more than 5 fixes"
  row $((NOW-9*86400)) 6 fff "empty or too long fix"
  echo "garbage line"; } > "$REFUSALS_LOG"
run "[$(card 4 Now '[]' null $OLD)]"
check "#1137 week total counts last 7 days only" 'echo "$out" | grep -q "^auto-review refusals this week: 5 (0 later approved by hand)"'
check "#1137 top 3 by count, ties by name" '[ "$(echo "$out" | grep -c "^  check ")" = 3 ] && echo "$out" | grep -q "^  check .empty or too long fix.: 2 refused, 0 false" && ! echo "$out" | grep -q "secret or home-path shape.: 1"'
check "#1137 no false refusal: no suggestion" '! echo "$out" | grep -q "suggest:"'
echo ok > "$T/rv/pr-1-aaa.ok"
run "[$(card 4 Now '[]' null $OLD)]"
check "#1137 approved by hand counts as false, suggests the rule" 'echo "$out" | grep -q "2 refused, 1 false" && echo "$out" | grep -q "suggest: look at the .empty or too long fix. rule first: 1 of 2"'
rm "$T/rv/pr-1-aaa.ok"; echo ok > "$T/rv/pr-3-ccc.ok"; echo ok > "$T/rv/pr-4-ddd.ok"
run "[$(card 4 Now '[]' null $OLD)]"
check "#1137 only the top cause with false refusals is suggested" '[ "$(echo "$out" | grep -c "suggest:")" = 1 ] && echo "$out" | grep -q "suggest: look at the .changes with no fix."'
{ row $((NOW-100)) 4 ddd "secret or home-path shape"; } > "$REFUSALS_LOG"
run "[$(card 4 Now '[]' null $OLD)]"
check "#1137 security check is never suggested for loosening" 'echo "$out" | grep -q "suggest: .secret or home-path shape. is a security check, keep it" && ! echo "$out" | grep -q "look at"'
check "#1137 report never changes the exit code" '[ $rc = 0 ]'
export REFUSALS_LOG=$T/none-refusals.jsonl
run "[$(card 4 Now '[]' null $OLD)]"
check "#1137 no log: no section" '[ "$out" = "ok: 1 cards checked" ]'
unset REFUSALS_LOG REVIEW_DIR

# #4097: hermetic. Defaults only (no log envs): every opened path
# must stay out of the real HOME, except this repo.
cat > "$T/trace.py" <<'PY'
import os, runpy, sys
log = open(sys.argv[1], "a")
def hook(ev, args):
    if ev == "open" and isinstance(args[0], (str, bytes)):
        log.write(os.path.abspath(os.fsdecode(args[0])) + "\n")
        log.flush()
sys.addaudithook(hook)
sys.argv = sys.argv[2:]
runpy.run_path(sys.argv[0], run_name="__main__")
PY
unset MANAGER_DUTIES_LOG
: > "$T/opened"
echo "[$(card 4 Now '[]' null $OLD)]" > "$T/cards.json"
out=$(python3 -I "$T/trace.py" "$T/opened" "$A" 2>&1)
leak=$(grep "^$REALHOME/" "$T/opened" | grep -v "^$ROOT/")
check "#4097 tool opens no real-HOME path (traced $(wc -l < "$T/opened"))" '[ -s "$T/opened" ] && [ -z "$leak" ] && [ "$out" = "ok: 1 cards checked" ]'
[ -n "$leak" ] && echo "      leak: $leak"
export MANAGER_DUTIES_LOG=$T/duties0.jsonl

if [ -z "${MUTANT:-}" ]; then
  mut() { # NAME SED-EXPR
    sed "$2" "$A" > "$T/mut.py"
    if AUDIT=$T/mut.py MUTANT=1 bash "$0" >/dev/null 2>&1; then
      out="$1 survived"; check "mutation caught: $1" false
    else check "mutation caught: $1" true; fi; }
  mut "owner rule" 's/and owner == MANAGER:/and False:/'
  mut "held skip" 's/held = HELD in labels or BLOCKED in labels/held = BLOCKED in labels/'
  mut "open only" 's/if c.get("state") != "OPEN" or held:/if held:/'
  mut "flag rule" 's/and epoch(c.get("updated")) <= fl.get("t", 0)/and False/'
  mut "off-board rule" 's/for n in sorted(set(issues) - on_board)/for n in []/'
  mut "refusal window" 's/if not now - 7 \* 86400 < t <= now:/if False:/'
  mut "false = ok file" 's/-{head}.ok/-{head}.nope/'
  mut "keep security checks" 's/if chk in KEEP_CHECKS:/if False:/'
  mut "done rows count" 's/fl.get("kind") not in NOT_FLAGS/True/'
  mut "#4097 real state path" 's|or os.path.expanduser("~/.local/state")|or os.path.expanduser("~" + __import__("getpass").getuser() + "/.local/state")|;s|os.environ.get("XDG_STATE_HOME")$|None|'
  mut "#3886 retested not a flag" 's/^NOT_FLAGS = ("done", "retested")/NOT_FLAGS = ("done",)/'
fi
echo "$pass passed, $fail failed"
[ $fail = 0 ]
