#!/bin/bash
# #1442: after relay posts a reply WITHOUT an ask marker to a board
# card, it runs the sweep's one-card check (sweep-needs-you.py --card
# N) so the card leaves "Waiting on user" at once. A reply with an ask
# marker never triggers it. Fake gh and a fake sweep that logs args.
# shellcheck disable=SC2016
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      log: $(cat "$T/sweep.log" 2>/dev/null)"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'G'
#!/usr/bin/env python3
import sys
a = sys.argv[1:]
path = ([x for x in a if x.startswith("repos/")] or [""])[0]
if path.count("/") == 2 and "POST" not in a:
    print(path[6:]); sys.exit(0)
print("{}" if "POST" in a else "[]")
G
cat > "$T/sweep" <<'G'
import os, sys
open(os.environ["SWEEP_LOG"], "a").write(os.environ.get("COMMS_REPO", "") + " " + " ".join(sys.argv[1:]) + "\n")
G
chmod +x "$T/gh"
export CLAUDE_AGENT=claude GH=$T/gh REPO=o/r SECRETARY_DB=$T/s.db LINK_REPO='' BOARD_CMD=
export SWEEP_NEEDS_YOU=$T/sweep SWEEP_LOG=$T/sweep.log
S="python3 -I $ROOT/tools/secretary"

$S say '#9' "Done, merged; nothing for you to decide." >/dev/null 2>&1
check "1 say queues, no check before the post" '[ ! -e "$T/sweep.log" ]'
out=$($S relay 2>&1); export out
check "2 relay of a no-ask reply runs --card 9 with the board repo" 'grep -qx "o/r --card 9" "$T/sweep.log"'
check "3 relay: last line stays the sent count (no failure)" 'echo "$out" | grep -q "relay: sent 1, failed 0"'
: > "$T/sweep.log"
$S say '#10' 'Ship it?
<!-- ask: yes | no -->' >/dev/null 2>&1
$S relay >/dev/null 2>&1
check "4 a reply with an ask marker never runs the check" '[ ! -s "$T/sweep.log" ]'
: > "$T/sweep.log"
$S relay >/dev/null 2>&1
check "5 nothing sent: no check" '[ ! -s "$T/sweep.log" ]'
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
