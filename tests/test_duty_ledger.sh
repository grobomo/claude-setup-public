#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests tools/duty-ledger (#1134) and its callers: approve-pr,
# hand-merge-pr, secretary, board, route-act, audit-manager-role.
# Fake gh/secretary/board; no network. Usage: bash tests/test_duty_ledger.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
L=${LEDGER:-$D/tools/duty-ledger}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
export MANAGER_DUTIES_LOG=$T/duties.jsonl CLAUDECODE=1 CLAUDE_AGENT=claude
unset MANAGER_DUTY MANAGER_DUTY_NESTED
rec() { python3 -I "$L" record "$@"; }
rows() { [ -f "$MANAGER_DUTIES_LOG" ] && wc -l <"$MANAGER_DUTIES_LOG" || echo 0; }
fresh() { rm -f "$MANAGER_DUTIES_LOG"; }

# --- the rules of record
fresh; rec approve-pr 12; rc=$?
t "manager call writes one row, exit 0" '[ $rc = 0 ] && [ "$(rows)" = 1 ]'
t "row has tool, duty 1, ref" 'python3 -I -c "
import json,sys
r=json.loads(open(sys.argv[1]).read())
sys.exit(0 if (r[\"tool\"],r[\"duty\"],r[\"ref\"])==(\"approve-pr\",1,\"12\") and r[\"t\"]>1e9 and r[\"time\"].endswith(\"Z\") else 1)" "$MANAGER_DUTIES_LOG"'
t "ledger file is 0600" '[ "$(stat -c %a "$MANAGER_DUTIES_LOG")" = 600 ]'
fresh; CLAUDE_AGENT=claude3 rec approve-pr 12
t "worker account claude3: no row" '[ "$(rows)" = 0 ]'
fresh; CLAUDE_AGENT=claude9 rec board-move 5
t "worker account claude9: no row" '[ "$(rows)" = 0 ]'
fresh; CLAUDE_AGENT=claude rec board-move 5
t "login claude (manager): row" '[ "$(rows)" = 1 ]'
fresh; env -u CLAUDECODE python3 -I "$L" record route-act 5
t "no Claude session (timer, router): no row" '[ "$(rows)" = 0 ]'
fresh; MANAGER_DUTY_NESTED=1 rec secretary-say 5
t "nested call: no row" '[ "$(rows)" = 0 ]'
fresh; MANAGER_DUTY=6 rec board-move 7
t "MANAGER_DUTY=6 overrides the default 14" 'grep -q "\"duty\": 6" "$MANAGER_DUTIES_LOG"'
fresh; MANAGER_DUTY=99 rec board-move 7
t "MANAGER_DUTY out of range: tool default 14" 'grep -q "\"duty\": 14" "$MANAGER_DUTIES_LOG"'
fresh; MANAGER_DUTY=abc rec approve-pr 7
t "MANAGER_DUTY not a number: tool default 1" 'grep -q "\"duty\": 1," "$MANAGER_DUTIES_LOG"'
fresh; rec nonsense-tool 7; rc=$?
t "unknown tool: no row, exit 0" '[ $rc = 0 ] && [ "$(rows)" = 0 ]'
fresh; for x in hand-merge-pr secretary-done secretary-say board-add route-act; do rec $x 1; done
t "default duties: hand-merge 2, secretary 3, board add 4, route-act 14" '[ "$(python3 -I -c "
import json,sys
print(*[json.loads(l)[\"duty\"] for l in open(sys.argv[1])])" "$MANAGER_DUTIES_LOG")" = "2 3 3 4 14" ]'
MANAGER_DUTIES_LOG=/nonexistent/dir/x/../log rec approve-pr 1; rc=$?
t "unwritable ledger: still exit 0" '[ $rc = 0 ]'
t "no GitHub write: the tool never runs gh" '! grep -n "\"gh\"\|gh pr\|gh issue" "$L" | grep -v "^[0-9]*:#\|never writes"'

# --- the weekly report
NOW=1800000000; DAY=86400
fresh
add() { echo "{\"t\": $1, \"duty\": $2}" >>"$MANAGER_DUTIES_LOG"; }
for i in 1 2 3 4 5; do add $((NOW - i*3600)) 1; done        # this week: duty 1 x5
for i in 1 2 3; do add $((NOW - DAY)) 3; done                # duty 3 x3
add $((NOW - 2*DAY)) 4; add $((NOW - 2*DAY)) 14; add $((NOW - 2*DAY)) 14   # 4 x1, 14 x2
add $((NOW - 8*DAY)) 1; add $((NOW - 9*DAY)) 1                # last week: duty 1 x2
add $((NOW - 20*DAY)) 3                                       # older: ignored
echo 'not json' >>"$MANAGER_DUTIES_LOG"
out=$(python3 -I "$L" week $NOW)
t "week: total 11, last week 2, +9" 'echo "$out" | head -1 | grep -q "11 manager calls (last week 2, +9)"'
t "week: top 3 only, in order 1,3,14" '[ "$(echo "$out" | grep -c "^  duty")" = 3 ] && [ "$(echo "$out" | grep "^  duty" | sed "s/^  duty \([0-9]*\).*/\1/" | tr "\n" " ")" = "1 3 14 " ]'
t "week: change per duty (duty 1: 5, last week 2, +3)" 'echo "$out" | grep -q "duty 1 (.*): 5 (last week 2, +3)"'
t "week: duty 4 (count 1) not in top 3" '! echo "$out" | grep -q "duty 4"'
t "week: a row exactly 7 days old is last week" '[ "$(printf "{\"t\": %s, \"duty\": 2}\n" $((NOW-7*DAY)) >"$T/e.jsonl"; MANAGER_DUTIES_LOG=$T/e.jsonl python3 -I "$L" week $NOW | head -1)" = "duties this week: 0 manager calls (last week 1, -1)" ]'
t "week: no rows, no output" '[ -z "$(MANAGER_DUTIES_LOG=$T/none python3 -I "$L" week $NOW)" ]'

# --- the callers write a row when run by the manager
mkdir -p "$T/bin"
H=0123456789abcdef0123456789abcdef01234567
cat >"$T/bin/gh" <<G
#!/bin/bash
echo '{"state":"OPEN","headRefOid":"$H"}'
G
cat >"$T/bin/sec" <<G
#!/bin/bash
# a counted tool: asks the ledger like the real secretary does
python3 -I "$L" record secretary-say 1
G
chmod +x "$T/bin/"*
printf 'REPO=o/cards\nPUBLIC_REPO=x/pub\n' >"$T/board.env"
fresh
PATH=$T/bin:$PATH SECRETARY=$T/bin/sec REVIEW_DIR=$T/rv BOARD_CONFIG=$T/board.env python3 -I "$D/tools/approve-pr" 479 >/dev/null 2>&1
t "approve-pr: one row (duty 1); its secretary say is nested, not counted" '[ "$(rows)" = 1 ] && grep -q "\"approve-pr\"" "$MANAGER_DUTIES_LOG"'
fresh
PATH=$T/bin:$PATH SECRETARY=$T/bin/sec REVIEW_DIR=$T/rv BOARD_CONFIG=$T/board.env CLAUDE_AGENT=claude4 python3 -I "$D/tools/approve-pr" 479 >/dev/null 2>&1
t "approve-pr run by a worker account: no row" '[ "$(rows)" = 0 ]'
fresh; export XDG_STATE_HOME=$T/state HOME=$T/home
mkdir -p "$T/home" "$T/state/claude-setup"
python3 -I "$D/tools/secretary" say >/dev/null 2>&1; python3 -I "$D/tools/secretary" "done" 4242 >/dev/null 2>&1
t "secretary say / done: rows even when the command then fails" '[ "$(rows)" = 2 ] && grep -q secretary-say "$MANAGER_DUTIES_LOG" && grep -q secretary-done "$MANAGER_DUTIES_LOG"'
fresh
printf 'REPO=o/r\n' >"$T/ra.env"
t "route-act by hand: one row (duty 14); the secretary it calls is nested" '
  BOARD_CONFIG=$T/ra.env SECRETARY=$T/bin/sec bash "$D/tools/route-act" note 5 hi >/dev/null 2>&1
  [ "$(rows)" = 1 ] && grep -q "\"route-act\", \"duty\": 14, \"ref\": \"5\"" "$MANAGER_DUTIES_LOG"'
fresh; env -u CLAUDECODE BOARD_CONFIG=$T/ra.env SECRETARY=$T/bin/sec bash "$D/tools/route-act" note 5 hi >/dev/null 2>&1
t "route-act from the router (no Claude session): no row" '[ "$(rows)" = 0 ]'

# board add / move: the gh stub fails, the row is still written (attempt by hand)
mkdir -p "$T/home/.config/claude-setup"
printf 'REPO=o/r\nPUBLIC_REPO=o/p\n' >"$T/home/.config/claude-setup/board.env"
printf '#!/bin/sh\necho "{}"; exit 1\n' >"$T/bin/gh"
fresh; PATH=$T/bin:$PATH python3 -I "$D/tools/board" move 5 Queued >/dev/null 2>&1
PATH=$T/bin:$PATH python3 -I "$D/tools/board" add "T" Queued >/dev/null 2>&1
t "board move: one row duty 14 ref 5" 'grep -q "\"board-move\", \"duty\": 14, \"ref\": \"5\"" "$MANAGER_DUTIES_LOG"'
t "board add: one row duty 4" 'grep -q "\"board-add\", \"duty\": 4" "$MANAGER_DUTIES_LOG"'
fresh; PATH=$T/bin:$PATH CLAUDE_AGENT=claude2 python3 -I "$D/tools/board" move 5 Queued >/dev/null 2>&1
t "board move by a worker: no row" '[ "$(rows)" = 0 ]'

echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
