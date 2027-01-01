#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test the daily hand-work fact (#4688, part of #4684): the
# counter's --fact line, the clock job that saves it, and the
# session-facts line that shows it (fresh, stale, absent).
set -u
cd "$(dirname "$0")/.." || exit 1
R=$PWD
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ck() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1"; echo "      got: ${out:-}"; fail=1; fi; }
# a fixture "manager" project dir for a working dir
W=$T/mgr.clone; mkdir -p "$W"
PD=$T/proj/$(echo "$W" | sed 's/[^A-Za-z0-9]/-/g'); mkdir -p "$PD"
cp tests/fixtures/hand-chores/transcript.jsonl "$PD/t.jsonl"
out=$(cd "$W" && "$R/tools/count-hand-chores" --dir "$T/proj" --now 2026-12-30T12:00:00Z --fact)
ck "fact: one line, 16 calls, top code-read, other-bash 6%" '[ "$out" = "Hand work 24h: 16 calls, 38 min; top code-read 19%; other-bash 6%" ]'
out=$("$R/tools/count-hand-chores" --dir "$T/none" --now 2026-12-30T12:00:00Z --fact)
ck "fact: no data is 0 calls, not a crash" 'echo "$out" | grep -q "^Hand work 24h: 0 calls"'
# the clock job
J=modules/clock/user-jobs.d/write-hand-chores-fact
ck "job: manifest daily 06:00 Chicago" 'python3 -I -c "import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m[\"at\"]==\"06:00\" and m[\"tz\"]==\"America/Chicago\" else 1)" $J.json'
ck "job: listed by jobs.py" 'CLOCK_JOBS_DIR=modules/clock/user-jobs.d python3 -I modules/clock/jobs.py --list-jobs | grep -q "^write-hand-chores-fact"'
S=$T/state
out=$(STATE_DIR=$S COUNT_CWD=$W bash $J 2>&1); rc=$?
ck "job: runs, exit 0, writes the line (real clock = window empty, still a line)" '[ $rc -eq 0 ] && grep -q "^Hand work 24h: " $S/hand-chores.fact'
echo "Hand work 24h: 5 calls, 9 min; top board 40%; other-bash 0%" > $S/hand-chores.fact
echo 'raise SystemExit(1)' > $T/bad
out=$(STATE_DIR=$S COUNT_CMD=$T/bad bash $J 2>&1); rc=$?
ck "job: failing count exits 1 and keeps the old line" '[ $rc -eq 1 ] && grep -q "5 calls" $S/hand-chores.fact && [ -z "$(ls $S | grep XXXX)" ] && [ "$(ls $S | wc -l)" = 1 ]'
echo pass > $T/empty
out=$(STATE_DIR=$S COUNT_CMD=$T/empty bash $J 2>&1); rc=$?
ck "job: a count that prints nothing exits 1, old line kept" "[ $rc -eq 1 ] && grep -q \"5 calls\" $S/hand-chores.fact"
# session facts
F=modules/claude/continuous-work/show-session-facts.sh
facts() { out=$(CLAUDE_WORK_SESSION=1 STATE_DIR=$S PACE_CMD="" MEMHOGS_CMD="" PROJECT_DIR=$T BOARD_CARDS_CACHE=$T/none sh $F </dev/null 2>&1 | grep "Hand work" || true); }
facts
ck "facts: fresh line shown" '[ "$out" = "- Hand work 24h: 5 calls, 9 min; top board 40%; other-bash 0%" ]'
touch -d "40 hours ago" $S/hand-chores.fact; facts
ck "facts: line older than 36 h is marked STALE" 'echo "$out" | grep -q "STALE"'
rm $S/hand-chores.fact; facts
ck "facts: no file, no line" '[ -z "$out" ]'
[ $fail -eq 0 ] && echo "ok hand-chores-fact"
exit $fail
