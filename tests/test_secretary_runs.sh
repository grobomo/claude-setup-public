#!/bin/bash
# Tests for `secretary watch-run` (#180): collect queues an item when
# a watched Actions run leaves "waiting" and when it completes. Fake
# gh: run state comes from $RUN ("status conclusion"), no network.
# shellcheck disable=SC2016
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'G'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
p = [x for x in a if x.startswith("repos/")]
if p and "/actions/runs?" in p[0]:  # #424 list: $LIST (missing = gh fails)
    if not os.path.exists(os.environ["LIST"]):
        sys.exit(1)
    print(open(os.environ["LIST"]).read())
    sys.exit(0)
if p and "/actions/runs/" in p[0]:
    f = os.environ["RUN"] + "." + p[0].rsplit("/", 1)[1]  # per run, else $RUN
    f = f if os.path.exists(f) else os.environ["RUN"]
    if not os.path.exists(f):
        sys.exit(1)
    st, co = (open(f).read().split() + [""])[:2]
    print(json.dumps({"status": st, "conclusion": co or None,
                      "html_url": "https://example.com/run"}))
    sys.exit(0)
print("[]")
G
chmod +x "$T/gh"
export GH=$T/gh RUN=$T/run LIST=$T/list REPO=o/r SECRETARY_DB=$T/s.db BOARD_CMD=
S="python3 -I $ROOT/tools/secretary"
items() { python3 -I -c 'import sqlite3,sys; print("\n".join(r[0] for r in sqlite3.connect(sys.argv[1]).execute("SELECT title FROM items WHERE kind=\"run\" ORDER BY id")))' "$SECRETARY_DB"; }

out=$($S watch-run o/pub 42 '#9' 2>&1)
check "R1 unknown run is refused" '[ $? -ne 0 ] && echo "$out" | grep -q "not found"'
out=$($S watch-run o/pub x '#9' 2>&1)
check "R2 run id must be a number" '[ $? -ne 0 ]'
out=$($S watch-run o/pub 42 9 2>&1)
check "R3 issue must be #N" '[ $? -ne 0 ]'

echo waiting > "$RUN"
out=$($S watch-run o/pub 42 '#9' 2>&1)
check "R4 watch-run records the run" '[ $? -eq 0 ] && echo "$out" | grep -q "watching run 42 (waiting) for o/r#9"'
$S collect >/dev/null 2>&1; out=$(items)
check "R5 still waiting: nothing queued" '[ -z "$out" ]'
echo in_progress > "$RUN"
$S collect >/dev/null 2>&1; out=$(items)
check "R6 approved: one item for the issue" '[ "$out" = "run 42 approved, now in_progress" ]'
$S collect >/dev/null 2>&1; out=$(items)
check "R7 no repeat while it runs" '[ "$(echo "$out" | wc -l)" = 1 ]'
out=$($S next 2>&1)
check "R8 next gives it with issue 9" 'echo "$out" | grep -q "#9" && echo "$out" | grep -q "approved"'
echo "completed success" > "$RUN"
$S collect >/dev/null 2>&1; out=$(items)
check "R9 completed: second item with result" 'echo "$out" | sed -n 2p | grep -qx "run 42 finished: success"'
echo "completed failure" > "$RUN"
$S collect >/dev/null 2>&1; out=$(items)
# shellcheck disable=SC2034 # read by check via eval
d=$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT done FROM runs WHERE run_id=42").fetchone()[0])' "$SECRETARY_DB")
check "R10 completed watch ends, no more items" '[ "$(echo "$out" | wc -l)" = 2 ] && [ "$d" = 1 ]'

echo in_progress > "$RUN"
$S watch-run o/pub 43 '#9' >/dev/null 2>&1
$S collect >/dev/null 2>&1; out=$(items)
check "R11 a run never waiting gives no approved item" '! echo "$out" | grep -q "run 43"'
python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute("UPDATE runs SET created=\"2000-01-01T00:00:00Z\" WHERE run_id=43"); c.commit()' "$SECRETARY_DB"
$S collect >/dev/null 2>&1
out=$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT done FROM runs WHERE run_id=43").fetchone()[0])' "$SECRETARY_DB")
check "R12 watch dropped after 7 days" '[ "$out" = 1 ]'


# #424: dispatched runs are found without watch-run
lst() { # ID STATUS ...: the run list gh returns
  python3 -I -c 'import json,sys; a=sys.argv[2:]; json.dump({"workflow_runs":[{"id":int(a[i]),"status":a[i+1]} for i in range(0,len(a),2)]},open(sys.argv[1],"w"))' "$LIST" "$@"; }
rows() { python3 -I -c 'import sqlite3,sys; print("\n".join("%s %s %s" % r for r in sqlite3.connect(sys.argv[1]).execute("SELECT run_id,issue,done FROM runs WHERE run_id>=50 ORDER BY id")))' "$SECRETARY_DB"; }
alerts() { python3 -I -c 'import sqlite3,sys; print("\n".join(r[0] for r in sqlite3.connect(sys.argv[1]).execute("SELECT title FROM items WHERE kind=\"alert\" ORDER BY id")))' "$SECRETARY_DB"; }
ob() { python3 -I -c 'import sqlite3,sys; print("\n".join(r[0] for r in sqlite3.connect(sys.argv[1]).execute("SELECT body FROM outbox WHERE issue=? ORDER BY id", (int(sys.argv[2]),))))' "$SECRETARY_DB" "$1"; }
check "R12b watched run with a card: result also queued as a [router] comment" '[ "$(ob 9 | grep -c "^\[router\] run 42 ")" = 2 ]'
lst 50 in_progress; echo in_progress > "$RUN.50"
out=$($S collect 2>&1)
check "R13 collect finds a dispatched run with no watch-run (no card)" '[ "$(rows)" = "50 0 0" ] && echo "$out" | grep -q "runs found: 50"'
$S collect >/dev/null 2>&1
check "R14 found once, not twice" '[ "$(rows)" = "50 0 0" ] && [ -z "$(alerts)" ]'
echo "completed failure" > "$RUN.50"
$S collect >/dev/null 2>&1; out=$(alerts)
check "R15 no card: finish is an alert item, nothing posted" '[ "$out" = "run 50 finished: failure (no card)" ] && [ -z "$(ob 0)" ]'
lst 50 completed 51 waiting; echo waiting > "$RUN.51"
$S collect >/dev/null 2>&1
out=$($S watch-run o/r 51 '#7' 2>&1)
check "R16 watch-run links the found run (one row, card 7)" '[ "$(rows | grep -c "^51 ")" = 1 ] && rows | grep -qx "51 7 0"'
echo in_progress > "$RUN.51"
$S collect >/dev/null 2>&1; out=$(ob 7)
check "R17 approved: [router] comment on card 7 with the link" '[ "$out" = "[router] run 51 approved, now in_progress (o/r) https://example.com/run" ]'
echo "completed success" > "$RUN.51"
$S collect >/dev/null 2>&1; $S collect >/dev/null 2>&1; out=$(ob 7)
check "R18 finished: one more comment, no repeats" '[ "$(echo "$out" | wc -l)" = 2 ] && echo "$out" | sed -n 2p | grep -q "run 51 finished: success"'
rm -f "$LIST"
out=$($S collect 2>&1)
check "R19 run list fails (no Actions/access): collect still works" '[ $? -eq 0 ]'
lst 52 queued
RUN_DISCOVER_MIN=0 $S collect >/dev/null 2>&1
check "R20 RUN_DISCOVER_MIN=0: no discovery" '! rows | grep -q "^52 "'

# #430: gsu runs are pending steps; the finish wakes without the quiet rule
pend() { $S pending 2>&1; }
$S gsu-run 20261209-120000 '#8' '#9' >/dev/null 2>&1; $S gsu-run 20261209-120000 '#8' >/dev/null 2>&1
echo waiting > "$RUN"; $S watch-run o/pub 60 '#9' >/dev/null 2>&1
out=$(pend)
check "G1 pending lists gsu (once) and deploy runs" '[ "$(echo "$out" | grep -c "^gsu 20261209-120000 running -> o/r#8")" = 1 ] && echo "$out" | grep -q "^deploy o/pub run 60 waiting -> o/r#9"'
$S collect >/dev/null 2>&1
check "G2 collect leaves a gsu row open" 'pend | grep -q "^gsu "'
# shellcheck disable=SC2034
u0=$($S status | sed -n 's/.*urgent \([0-9]*\),.*/\1/p')
out=$($S status); check "G3 status counts steps" 'echo "$out" | grep -q "steps [1-9][0-9]*, urgent"'
$S gsu-done 20261209-120000 ok >/dev/null 2>&1; $S gsu-done 20261209-120000 ok >/dev/null 2>&1
out=$(items)
check "G4 gsu ok: one item on card 8, step gone" '[ "$(echo "$out" | grep -c "gsu run 20261209-120000 finished: ok")" = 1 ] && ! pend | grep -q "^gsu "'
# shellcheck disable=SC2034
u1=$($S status | sed -n 's/.*urgent \([0-9]*\),.*/\1/p')
check "G5 the finish is urgent (wake skips the quiet rule)" '[ "$u1" = $((u0 + 1)) ]'
# #1178: a "watchdog urgent:" alert counts as urgent, other alerts do not
$S add-local alert "watchdog: other key" x >/dev/null 2>&1
# shellcheck disable=SC2034
u2=$($S status | sed -n 's/.*urgent \([0-9]*\),.*/\1/p')
check "G5b other alert: not urgent" '[ "$u2" = "$u1" ]'
$S add-local alert "watchdog urgent: worker:x" x >/dev/null 2>&1
# shellcheck disable=SC2034
u3=$($S status | sed -n 's/.*urgent \([0-9]*\),.*/\1/p')
check "G5c watchdog urgent alert: urgent" '[ "$u3" = $((u1 + 1)) ]'
$S gsu-run 20261210-120000 '#8' >/dev/null 2>&1; $S gsu-done 20261210-120000 failed >/dev/null 2>&1
out=$(items)
check "G6 gsu failed: no extra item (gsu-fail has its own), step gone" '! echo "$out" | grep -q 20261210 && ! pend | grep -q "^gsu "'
out=$($S gsu-run bad 2>&1); check "G7 bad run name refused" '[ $? -ne 0 ] || echo "$out" | grep -q usage'
out=$($S gsu-done 20261209-120000 maybe 2>&1)
check "G8 gsu-done needs ok|failed" 'echo "$out" | grep -q usage'

bodies() { python3 -I -c 'import sqlite3,sys; print("\n".join(r[0]+" || "+r[1] for r in sqlite3.connect(sys.argv[1]).execute("SELECT title,body FROM items WHERE kind=\"run\" ORDER BY id")))' "$SECRETARY_DB"; }
# #2217: gsu-done --text: the item says what the run did
$S gsu-run 20261220-120000 '#8' >/dev/null 2>&1
$S gsu-done 20261220-120000 ok --text "stopped at a check: the check for #8 failed, 1 step(s) skipped" '#8' >/dev/null 2>&1
check "G9 --text with a check stop: title says check failed, body has the text" 'bodies | grep -q "^gsu run 20261220-120000 finished: check failed || gsu run 20261220-120000 finished: stopped at a check: the check for #8"'
$S gsu-run 20261221-120000 '#8' >/dev/null 2>&1
$S gsu-done 20261221-120000 ok --text "every step passed" '#8' >/dev/null 2>&1
check "G10 --text clean: title ok" 'bodies | grep -q "^gsu run 20261221-120000 finished: ok || .*every step passed"'
$S gsu-run 20261222-120000 '#8' >/dev/null 2>&1
out=$($S gsu-done 20261222-120000 ok --text "caf$(printf '\303\251')" '#8' 2>&1)
check "G11 non-ASCII --text refused" '[ $? -ne 0 ] || echo "$out" | grep -q "ASCII"; ! bodies | grep -q 20261222'
out=$($S gsu-done 20261222-120000 ok --text 2>&1)
check "G12 --text without a value: usage" 'echo "$out" | grep -q usage'

echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
