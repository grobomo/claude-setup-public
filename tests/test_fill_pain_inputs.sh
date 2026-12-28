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
touch -d '100 seconds ago' "$I/.stamps/idle-with-work" "$I/.stamps/ci-failing"
run
t "half age is per input" '[ "$(cat $I/idle-with-work)" = idle-2 ] && [ "$(cat $I/ci-failing)" = run-B ]'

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

# Rate limit (#3604): exit 75 or a rate-limit last line is a SKIP.
RL='failed to get runs: HTTP 403: API rate limit exceeded for user ID 1.'
rl() { # PRODUCER-BODY
  mk ci-failing 'echo run-Z'; touch -d '2 hours ago' "$I/.stamps/ci-failing"
  run; [ -f "$I/ci-failing" ] || return 1
  mk ci-failing "$1"; touch -d '2 hours ago' "$I/.stamps/ci-failing"; run
}
rlok() { grep -qxF "SKIP ci-failing: rate limited: $1" "$T/out" && rc 0 && ! [ -e "$I/ci-failing" ] && ! [ -e "$I/.stamps/ci-failing" ] && ! grep -q "^FAIL" "$T/out"; }
rl "echo '$RL' >&2; exit 1"
t "rate limit line: SKIP, file and stamp gone, exit 0" 'rlok "$RL"'
rl "echo '$RL' >&2; exit 75"
t "exit 75: SKIP, file and stamp gone, exit 0" 'rlok "$RL"'
SL='HTTP 403: You have exceeded a secondary rate limit.'
rl "echo '$SL' >&2; exit 1"
t "secondary rate limit: SKIP, exit 0" 'rlok "$SL"'
rl "echo 'HTTP 404: Not Found' >&2; exit 1"
t "other exit-1 line still FAIL, exit 1" 'grep -qx "FAIL ci-failing: producer failed (exit 1): HTTP 404: Not Found" $T/out && rc 1 && [ -f $I/ci-failing ]'
mk state-mismatch "echo '$RL' >&2; exit 1"
run
t "rate-limited two-row producer: both SKIP" 'grep -qxF "SKIP state-mismatch-board: rate limited: $RL" $T/out && grep -qxF "SKIP state-mismatch-hub-tasks: rate limited: $RL" $T/out'
rm -f "$P/state-mismatch"; mk ci-failing 'echo run-B'; run; rm -f "$I/worker-unsaved"

# A producer that fails on first run leaves no file.
mk worker-unsaved 'exit 1'
run
t "failed first run makes no file" '! [ -e $I/worker-unsaved ]'


# Card #3316: refresh at half age, one run per producer, SKIP clears.
T2=$T/h P2=$T/h/prod I2=$T/h/in
mkdir -p "$P2"
r2() { "$F" --inputs-dir "$I2" --producers-dir "$P2" >"$T/out2" 2>&1; echo $? >"$T/rc2"; }
mk2() { printf '#!/bin/bash\n%s\n' "$2" >"$P2/$1"; chmod +x "$P2/$1"; }
mk2 ci-failing 'echo v1'
r2
mk2 ci-failing 'echo v2'
touch -d '155 seconds ago' "$I2/.stamps/ci-failing"
r2
t "stamp max/2+5 s old is filled" '[ "$(cat $I2/ci-failing)" = v2 ]'
mk2 ci-failing 'echo v3'
touch -d '145 seconds ago' "$I2/.stamps/ci-failing"
r2
t "stamp max/2-5 s old is fresh" '[ "$(cat $I2/ci-failing)" = v2 ] && grep -q "^fresh ci-failing" $T/out2'
# Two rows, one producer: one run, both files filled.
rm -rf "$I2"
mk2 ci-failing 'echo x'
mk2 unsaved-work 'echo run >>'"$T"'/count; echo "{\"handoff\": 1, \"last_run\": 2}"'
r2
t "two-row producer runs once" '[ "$(wc -l <$T/count)" = 1 ] && [ "$(cat $I2/unsaved-work-handoff)" = 1 ] && [ "$(cat $I2/unsaved-work-last-run)" = 2 ]'
# One row fresh, sibling due: one run, both refilled.
mk2 unsaved-work 'echo run >>'"$T"'/count; echo "{\"handoff\": 5, \"last_run\": 6}"'
touch -d '200 seconds ago' "$I2/.stamps/unsaved-work-last-run"
r2
t "due sibling refills fresh row, one run" '[ "$(wc -l <$T/count)" = 2 ] && [ "$(cat $I2/unsaved-work-handoff)" = 5 ] && [ "$(cat $I2/unsaved-work-last-run)" = 6 ]'
# Exit 3 clears files and stamps of the producer.
mk2 unsaved-work 'echo no handoff >&2; exit 3'
touch -d '200 seconds ago' "$I2/.stamps/unsaved-work-last-run"
r2
t "exit 3 removes files and stamps" '! ls $I2/unsaved-work-* $I2/.stamps/unsaved-work-* 2>/dev/null | grep -q .'
t "exit 3 prints SKIP, exit 0" 'grep -q "^SKIP unsaved-work-handoff: no handoff$" $T/out2 && [ "$(cat $T/rc2)" = 0 ]'
# Failure keeps the old file.
mk2 unsaved-work 'echo "{\"handoff\": 1, \"last_run\": 2}"'
rm -f "$I2"/unsaved-work-*; r2
mk2 unsaved-work 'echo bad >&2; exit 1'
touch -d '200 seconds ago' "$I2/.stamps/unsaved-work-handoff"
r2
t "failure keeps old file, FAIL, exit 1" '[ -f $I2/unsaved-work-handoff ] && grep -q "^FAIL unsaved-work-handoff: producer failed (exit 1): bad$" $T/out2 && [ "$(cat $T/rc2)" = 1 ]'
t "no run temp file left" '[ -z "$(ls -A $I2 | grep "^\.run")" ]'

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
t "stale file refills its sibling too (#3316)" 'grep -q "^filled state-mismatch-board" $T/rout && grep -q "^filled state-mismatch-hub-tasks" $T/rout'
# Handoff older than last run: sensor says pain.
touch -d '1 hour ago' "$R/last"; touch -d '2 hours ago' "$R/hand"
touch -d '2 hours ago' "$RI/.stamps/unsaved-work-handoff" "$RI/.stamps/unsaved-work-last-run"
realrun
t "older handoff stays pain" '! PAIN_HANDOFF_FILE=$RI/unsaved-work-handoff PAIN_LAST_RUN_FILE=$RI/unsaved-work-last-run python3 -I $RS/unsaved-work'
# A producer that cannot give the key fails that file only.
t "tool-crash is not in the table" '! grep -q "^tool-crash" "$F"'

# --only NAME (#3519): only that producer, only its file and stamp, even fresh.
O=$T/only; OI=$O/in; mkdir -p "$O/p"
mko() { printf '#!/bin/bash\necho %s >>%s/log; echo %s\n' "$1" "$O" "$2" >"$O/p/$1"; chmod +x "$O/p/$1"; }
mko idle-with-work idle-A; mko ci-failing ci-A
"$F" --inputs-dir "$OI" --producers-dir "$O/p" >/dev/null 2>&1
: >"$O/log"; rm -f "$OI/.heartbeat"
touch -d '1 hour ago' "$OI/.stamps/ci-failing"
mko idle-with-work idle-B; mko ci-failing ci-B
ci_m=$(stat -c %Y "$OI/.stamps/ci-failing")
"$F" --inputs-dir "$OI" --producers-dir "$O/p" --only idle-with-work >"$T/oout" 2>&1; orc=$?
t "--only runs only that producer" '[ $orc = 0 ] && [ "$(cat $O/log)" = idle-with-work ]'
t "--only rewrites its file, fresh or not" '[ "$(cat $OI/idle-with-work)" = idle-B ]'
t "--only renews its stamp" '[ "$(( $(date +%s) - $(stat -c %Y $OI/.stamps/idle-with-work) ))" -lt 100 ]'
t "--only leaves other file and stamp" '[ "$(cat $OI/ci-failing)" = ci-A ] && [ "$(stat -c %Y $OI/.stamps/ci-failing)" = "$ci_m" ]'
t "--only writes no heartbeat" '! [ -e $OI/.heartbeat ]'
"$F" --inputs-dir "$OI" --producers-dir "$O/p" --only nope >/dev/null 2>&1; orc=$?
t "--only unknown name exits 2" '[ $orc = 2 ]'

[ $fail = 0 ] && echo "all ok"
exit $fail
