#!/bin/bash
# Tests for tools/fill-pain-inputs (#2295). Fake producers dir only.
# shellcheck disable=SC2016,SC2034,SC2317
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
F=${FILL:-$D/tools/fill-pain-inputs}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }

P=$T/prod I=$T/in
mkdir -p "$P"
mk() { printf '#!/bin/bash\n%s\n' "$2" >"$P/$1"; chmod +x "$P/$1"; }
run() { "$F" --inputs-dir "$I" --producers-dir "$P" >"$T/out" 2>&1; echo $? >"$T/rc"; }
rc() { [ "$(cat "$T/rc")" = "$1" ]; }

mk ci-failing 'echo run-A'
mk main-red 'echo red-A'
run
t "missing input is filled" '[ "$(cat $I/ci-failing)" = run-A ] && [ "$(cat $I/main-red)" = red-A ]'
t "mode 0644" '[ "$(stat -c %a $I/ci-failing)" = 644 ]'
t "new dir ends 0755" '[ "$(stat -c %a $I)" = 755 ]'
t "heartbeat written" '[ -f $I/.heartbeat ]'
t "missing producer is skipped, exit 0" 'rc 0 && ! [ -e $I/bad-post ]'
t "no temp files left" '[ -z "$(ls -A $I | grep -v "^ci-failing$\|^main-red$\|^.stamps$\|^.heartbeat$")" ]'

# An existing dir keeps its mode (#2377).
chmod 2750 "$I"
run
t "existing 2750 dir keeps its mode" '[ "$(stat -c %a $I)" = 2750 ]'
chmod 0755 "$I"

# Fresh input is not refilled.
mk ci-failing 'echo run-B'
run
t "fresh input kept" '[ "$(cat $I/ci-failing)" = run-A ]'

# Stale input is refilled (stamp older than 300 s).
touch -d '2 hours ago' "$I/.stamps/ci-failing"
run
t "stale input refilled" '[ "$(cat $I/ci-failing)" = run-B ]'
t "stamp renewed" '[ "$(( $(date +%s) - $(stat -c %Y $I/.stamps/ci-failing) ))" -lt 100 ]'

# Per-input age: idle-with-work (120 s) stale at 3 min, ci-failing (300 s) not.
mk idle-with-work 'echo idle-1'
run
mk idle-with-work 'echo idle-2'; mk ci-failing 'echo run-C'
touch -d '3 minutes ago' "$I/.stamps/idle-with-work" "$I/.stamps/ci-failing"
run
t "max age is per input" '[ "$(cat $I/idle-with-work)" = idle-2 ] && [ "$(cat $I/ci-failing)" = run-B ]'

# Future stamp counts as stale.
touch -d 'tomorrow' "$I/.stamps/main-red"
mk main-red 'echo red-B'
run
t "future-dated stamp is stale" '[ "$(cat $I/main-red)" = red-B ]'

# Stamp present but output file gone: refilled.
rm "$I/main-red"; mk main-red 'echo red-C'
run
t "stamp without file is refilled" '[ "$(cat $I/main-red)" = red-C ]'

# Output file present but no stamp: refilled.
rm "$I/.stamps/main-red"; mk main-red 'echo red-E'
run
t "file without stamp is refilled" '[ "$(cat $I/main-red)" = red-E ]'

# Failing producer keeps old file and stamp, does not stop the others.
mk ci-failing 'echo half; echo first >&2; echo boom-last >&2; exit 1'
mk main-red 'echo red-D'
mk bad-post 'echo post-1'
touch -d '2 hours ago' "$I/.stamps/ci-failing" "$I/.stamps/main-red"
before=$(stat -c %Y "$I/.stamps/ci-failing")
run
t "failing producer keeps old file" '[ "$(cat $I/ci-failing)" = run-B ]'
t "failing producer keeps old stamp" '[ "$(stat -c %Y $I/.stamps/ci-failing)" = "$before" ]'
t "later producers still run" '[ "$(cat $I/main-red)" = red-D ] && [ "$(cat $I/bad-post)" = post-1 ]'
t "failure gives exit 1" 'rc 1 && grep -q "FAIL ci-failing" $T/out'
t "FAIL line has exit and last stderr" 'grep -q "^FAIL ci-failing: producer failed (exit 1): boom-last$" $T/out'
t "heartbeat written after failure" '[ "$(( $(date +%s) - $(stat -c %Y $I/.heartbeat) ))" -lt 100 ]'

# Exit 3 = no source: one SKIP line, not a failure.
mk ci-failing 'echo x; echo no source here >&2; exit 3'
mk worker-unsaved 'echo ok'
touch -d '2 hours ago' "$I/.stamps/ci-failing"
run
t "exit 3 prints one SKIP line" '[ "$(grep -c "^SKIP ci-failing: no source here$" $T/out)" = 1 ] && ! grep -q "^FAIL" $T/out'
t "exit 3 keeps exit 0" 'rc 0'
t "no stderr text when silent" 'mk ci-failing "exit 1"; touch -d "2 hours ago" $I/.stamps/ci-failing; run; grep -q "(exit 1): no stderr$" $T/out'
t "no err temp files left" '[ -z "$(ls -A $I | grep "err")" ]'
rm -f "$I/worker-unsaved"; mk ci-failing 'echo run-B'

# A producer that fails on first run leaves no file.
mk worker-unsaved 'exit 1'
run
t "failed first run makes no file" '! [ -e $I/worker-unsaved ]'

# Usage.
t "no inputs dir is exit 2" '"$F" --producers-dir "$P" >/dev/null 2>&1; [ $? = 2 ]'
t "env inputs dir works" 'PAIN_INPUTS_DIR=$T/in2 PAIN_PRODUCERS_DIR=$P "$F" >/dev/null; [ "$(cat $T/in2/main-red)" = red-D ]'

# Two-file inputs with the real producers (#2318): stub data in, four "filled".
RP=$D/modules/pain/producers RS=$D/modules/pain/sensors
R=$T/real RI=$T/rin
mkdir -p "$R"
echo '{"tasks": []}' >"$R/hub.json"
echo '[{"number": 7, "status": "Queued", "labels": []}]' >"$R/board.json"
echo 7 >"$R/blocks"
echo old >"$R/last"; echo new >"$R/hand"
touch -d '2 hours ago' "$R/last"; touch -d '1 hour ago' "$R/hand"
realrun() {
  env PAIN_HUB_TASKS_CMD="cat $R/hub.json" PAIN_BOARD_CMD="cat $R/board.json" \
    PAIN_STATUS_BLOCKS_CMD="cat $R/blocks" PAIN_HANDOFF_SRC="$R/hand" \
    PAIN_LAST_RUN_SRC="$R/last" "$F" --inputs-dir "$RI" --producers-dir "$RP" \
    >"$T/rout" 2>&1
}
realrun
t "four two-file inputs filled" '[ "$(grep -c "^filled \(state-mismatch\|unsaved-work\)" $T/rout)" = 4 ]'
t "no skip for the four" '! grep -q "skip \(state-mismatch\|unsaved-work\)" $T/rout'
t "board file has cards" 'python3 -I -c "import json,sys;d=json.load(open(sys.argv[1]));sys.exit(d[\"cards\"][0][\"card\"]!=7)" $RI/state-mismatch-board'
t "hub file has tasks" 'python3 -I -c "import json,sys;sys.exit(\"tasks\" not in json.load(open(sys.argv[1])))" $RI/state-mismatch-hub-tasks'
t "handoff newer than last run" '[ $RI/unsaved-work-handoff -nt $RI/unsaved-work-last-run ]'
t "unsaved sensor sees cleared" 'PAIN_HANDOFF_FILE=$RI/unsaved-work-handoff PAIN_LAST_RUN_FILE=$RI/unsaved-work-last-run python3 -I $RS/unsaved-work'
t "mtime offset is small" '[ "$(( $(date +%s) - $(stat -c %Y $RI/unsaved-work-handoff) ))" -lt 10 ]'
# Stale check is per file.
touch -d '2 hours ago' "$RI/.stamps/state-mismatch-board"
echo '[{"number": 8, "status": "Queued", "labels": []}]' >"$R/board.json"
realrun
t "only the stale file refills" 'grep -q "^filled state-mismatch-board" $T/rout && grep -q "^fresh state-mismatch-hub-tasks" $T/rout'
# Handoff older than last run: sensor says pain.
touch -d '1 hour ago' "$R/last"; touch -d '2 hours ago' "$R/hand"
touch -d '2 hours ago' "$RI/.stamps/unsaved-work-handoff" "$RI/.stamps/unsaved-work-last-run"
realrun
t "older handoff stays pain" '! PAIN_HANDOFF_FILE=$RI/unsaved-work-handoff PAIN_LAST_RUN_FILE=$RI/unsaved-work-last-run python3 -I $RS/unsaved-work'
# A producer that cannot give the key fails that file only.
t "tool-crash is not in the table" '! grep -q "^tool-crash" "$F"'

[ $fail = 0 ] && echo "all ok"
exit $fail
