#!/bin/bash
# #1442: after `secretary relay` posts a reply WITHOUT an ask marker on
# a board card, it runs the sweep's `--card N` at once. A reply with a
# marker, a failed post, or another repo never does. Fake gh, fake sweep.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'G'
#!/bin/bash
[ -n "$POST_FAIL" ] && [[ " $* " == *" POST "* ]] && { echo "gh: HTTP 502" >&2; exit 1; }
if [[ " $* " == *" POST "* ]]; then echo '{}'; else echo "o/r"; fi
G
cat > "$T/sweep" <<'G'
#!/usr/bin/env python3
import os, sys
open(os.environ["SWEEP_LOG"], "a").write(" ".join(sys.argv[1:]) + "\n")
G
chmod +x "$T/gh"
export CLAUDE_AGENT=claude GH=$T/gh REPO=o/r SECRETARY_DB=$T/s.db LINK_REPO='' \
  BOARD_CMD=/bin/true SWEEP_CMD=$T/sweep SWEEP_LOG=$T/log
touch "$SWEEP_LOG"
S="python3 -I $ROOT/tools/secretary"
$S say 'o/r#9' "Got it, thanks for the answer" >/dev/null 2>&1; out=$($S relay 2>&1)
check "reply, no marker: sweep --card 9 runs" 'grep -qx -- "--card 9" "$SWEEP_LOG"'
: > "$SWEEP_LOG"
$S say 'o/r#10' "Which one?
<!-- ask: a | b -->" >/dev/null 2>&1; out=$($S relay 2>&1)
check "reply with ask marker: sweep not run" '[ ! -s "$SWEEP_LOG" ]'
$S say 'o/r#11' "plain note" >/dev/null 2>&1; out=$(POST_FAIL=1 $S relay 2>&1)
check "post fails: sweep not run" '[ ! -s "$SWEEP_LOG" ]'
out=$($S relay 2>&1)
check "retry posts it: sweep --card 11 runs" 'grep -qx -- "--card 11" "$SWEEP_LOG"'
: > "$SWEEP_LOG"
$S say 'x/y#12' "other repo" >/dev/null 2>&1; out=$($S relay 2>&1)
check "other repo: sweep not run" '[ ! -s "$SWEEP_LOG" ]'
unset SWEEP_CMD
$S say 'o/r#13' "no sweep cmd, board faked" >/dev/null 2>&1; out=$($S relay 2>&1)
check "BOARD_CMD set, no SWEEP_CMD: real sweep never run" '[ ! -s "$SWEEP_LOG" ]'
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
