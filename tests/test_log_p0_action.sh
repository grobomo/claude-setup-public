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
rm -f "$STATE_DIR/p0-actions.tsv"
k=$("$R/tools/delegate" "check the timer, part of #1728") || f delegate
grep -q "$k" "$STATE_DIR/p0-actions.tsv" || f "delegate P0 not logged"
"$R/tools/delegate" "check another timer" >/dev/null
[ "$(wc -l < "$STATE_DIR/p0-actions.tsv")" = 1 ] || f "non-P0 logged"
CLOCK_JOBS_DIR="$R/modules/clock/user-jobs-fast.d" python3 -I "$R/modules/clock/jobs.py" --list-jobs | grep -q "^post-p0-action-log.every=15.*timeout=10$" || f manifest
echo PASS
