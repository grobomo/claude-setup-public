#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4498: log-p0-action appends rows, --post sends new rows once, a failed
# post keeps them, the job is in the manifest, delegate logs a P0 text.
R="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T/s CLAUDE_AGENT=manager
printf '#!/bin/bash\ncat "$3" >> "%s/posts"; echo "$1" >> "%s/cards"\n' "$T" "$T" > "$T/ok"
printf '#!/bin/bash\nexit 1\n' > "$T/bad"; chmod +x "$T/ok" "$T/bad"
L="$R/tools/log-p0-action"
f() { echo "FAIL $1"; exit 1; }
"$L" "saw a" "did b" "why c" "#1" || f append
"$L" "x" 2>/dev/null; [ $? = 2 ] || f usage
[ "$(wc -l < "$STATE_DIR/p0-actions.tsv")" = 1 ] || f "one row"
POST_CMD="$T/bad" "$L" --post || f "bad exit"
[ ! -f "$STATE_DIR/p0-actions.posted" ] || f "bad advanced"
POST_CMD="$T/ok" "$L" --post || f post
grep -q 'saw a | did b | why c | #1' "$T/posts" || f "row text"
grep -qx '#4455' "$T/cards" || f "card from config"
POST_CMD="$T/ok" "$L" --post; [ "$(wc -l < "$T/cards")" = 1 ] || f "reposted"
"$L" "saw 2" "did 2" "why 2" "#2"
POST_CMD="$T/ok" "$L" --post
[ "$(grep -c 'saw 2' "$T/posts")" = 1 ] && [ "$(grep -c 'saw a' "$T/posts")" = 1 ] || f "only new row"
# #4664: the real --post body goes through the real evidence gate (no stub).
# GH is a fake that finds every issue; the model hook is off.
printf '#!/bin/bash\nexit 0\n' > "$T/gh"; chmod +x "$T/gh"
gate() { GH="$T/gh" CLAIM_GATE_HOOK=/nonexistent python3 -I -c '
import sys; sys.path.insert(0, sys.argv[1]); import claim_gate
p = claim_gate.check(open(sys.argv[2]).read(), "secretary say")
print("\n".join(p)); sys.exit(1 if p else 0)' "$R/tools" "$1"; }
rm -f "$STATE_DIR/p0-actions.posted"; : > "$T/posts"
export P0_LOG_REPO=acme/claude-comms
"$L" "saw 3 failures" "did fix #77" "why d" "dl-x"
POST_CMD="$T/ok" "$L" --post
gate "$T/posts" || f "real body refused by the gate"
grep -q '^- acme/claude-comms#77$' "$T/posts" || f "row ref not in Evidence"
grep -v '^Evidence:' "$T/posts" | sed '/^- /d' > "$T/old"   # old body: no Evidence part
gate "$T/old" >/dev/null && f "old body passed the gate"
# #4664: N refused posts in a row raise one pain signal; a good post resets
printf '#!/bin/bash\necho "$*" >> "%s/pain.log"\n' "$T" > "$T/pain"; chmod +x "$T/pain"
"$L" "saw 4" "did 4" "why 4" "#4"
for _ in 1 2 3; do PAIN_CMD="$T/pain" POST_CMD="$T/bad" "$L" --post 2>/dev/null; done
[ ! -s "$T/pain.log" ] || f "pain raised before 3 unfinished runs ended"
for _ in 4 5; do PAIN_CMD="$T/pain" POST_CMD="$T/bad" "$L" --post 2>/dev/null; done
[ "$(wc -l < "$T/pain.log")" = 1 ] || f "pain not raised exactly once"
POST_CMD="$T/ok" "$L" --post; [ ! -f "$STATE_DIR/p0-actions.failed" ] || f "count not reset"
# #4813: a post killed at its time limit counts as failed; the run after 3 raises one pain call
printf '#!/bin/bash\nsleep 30\n' > "$T/slow"; chmod +x "$T/slow"
rm -f "$STATE_DIR/p0-actions.failed" "$T/pain.log"; : > "$T/pain.log"
"$L" "saw 5" "did 5" "why 5" "#5"
for _ in 1 2 3 4; do PAIN_CMD="$T/pain" POST_CMD="$T/slow" timeout -s KILL 4 "$L" --post 2>/dev/null; done
[ "$(wc -l < "$T/pain.log")" = 1 ] || f "killed posts: pain not raised exactly once"
[ "$(cat "$STATE_DIR/p0-actions.failed")" = 4 ] || f "killed posts not counted"
POST_CMD="$T/ok" "$L" --post; [ ! -f "$STATE_DIR/p0-actions.failed" ] || f "count not cleared after killed"
rm -f "$STATE_DIR/p0-actions.tsv"
k=$("$R/tools/delegate" --draft "check the timer, part of #1728") || f delegate
grep -q "$k" "$STATE_DIR/p0-actions.tsv" || f "delegate P0 not logged"
"$R/tools/delegate" --draft "check another timer" >/dev/null
[ "$(wc -l < "$STATE_DIR/p0-actions.tsv")" = 1 ] || f "non-P0 logged"
CLOCK_JOBS_DIR="$R/modules/clock/user-jobs-fast.d" python3 -I "$R/modules/clock/jobs.py" --list-jobs | grep -q "^post-p0-action-log.every=15.*timeout=10$" || f manifest
echo PASS
