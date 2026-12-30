#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests for tools/post-assign-progress and the assign-of-N topic check in tools/board (#4257).
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
export STATE_DIR=$T/sd GH=$T/gh SECRETARY=$T/sec REPO=o/cards PUBLIC_REPO=o/pubs NOW=1000000 CLAIM_GATE_HOOK=$T/nohook CLAIM_GATE_LOG=$T/cg.log
printf '1199\tvps|ssh\n' > "$T/topics"; export ASSIGN_TOPICS_FILE=$T/topics
mkdir -p "$STATE_DIR"
cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
open(os.environ["STATE_DIR"] + "/calls", "a").write(" ".join(a[:2]) + "\n")
if a[0] == "api" or a[:2] == ["pr", "view"]: sys.exit(0)  # claim-gate evidence lookup
rep = a[a.index("-R") + 1] if "-R" in a else ""
if (a[0] == "issue" and rep != "o/cards") or (a[0] == "pr" and rep != "o/pubs"): sys.exit(1)  # lesson 422
fresh = "1970-01-12T00:00:00Z"; old = "1970-01-01T00:00:00Z"
if a[:2] == ["issue", "list"] and "closed" in a:
    print(json.dumps([{"number": 5, "title": "ssh key only", "body": "", "closedAt": fresh},
                      {"number": 4, "title": "ssh null body", "body": None, "closedAt": fresh},
                      {"number": 6, "title": "ssh old", "body": "", "closedAt": old},
                      {"number": 7, "title": "comms app", "body": "", "closedAt": fresh}]))
elif a[:2] == ["issue", "list"]:
    print(json.dumps([{"number": 9, "title": "vps quickstart step", "body": ""}, {"number": 8, "title": "vps firewall", "body": ""}]))
elif a[:2] == ["pr", "list"] and "merged" in a:
    print(json.dumps([{"number": 20, "title": "#5 ssh (part of #1199)", "body": "", "mergedAt": fresh},
                      {"number": 21, "title": "#7 comms (part of #1199)", "body": "", "mergedAt": fresh}]))
elif a[:2] == ["pr", "list"]:
    print(json.dumps([{"number": 30, "title": "#8 vps (part of #1199)", "body": "", "reviewDecision": ""},
                      {"number": 31, "title": "#9 vps (part of #1199)", "body": "", "reviewDecision": "APPROVED"}]))
else:
    sys.exit(1)
STUB
cat > "$T/sec" <<'STUB'
#!/bin/sh
# fake secretary: record the args, keep the text
echo "$*" >> "$STATE_DIR/secargs"; for last; do :; done; printf '%s' "$last" > "$STATE_DIR/posted"
STUB
chmod +x "$T/gh" "$T/sec"
out=$(python3 -I "$ROOT/tools/post-assign-progress" 1199 2>&1); rc=$?; echo "$out" >&2
posted=$(cat "$STATE_DIR/posted" 2>/dev/null)
: "$posted" "$rc"  # read by the eval checks
check "posts once" '[ $rc = 0 ] && [ -n "$posted" ]'
check "posts as L4 service to the card repo, no bare gh comment" 'grep -q "^say --no-ask --as L4 service o/cards#1199 " "$STATE_DIR/secargs" && ! grep -q "issue comment" "$STATE_DIR/calls"'
check "four counts" 'echo "$posted" | grep -q "Cards closed: 2" && echo "$posted" | grep -q "PRs merged: 1" && echo "$posted" | grep -q "Next step: #8 vps firewall" && echo "$posted" | grep -q "PRs waiting on review: 1"'
out=$(python3 -I "$ROOT/tools/post-assign-progress" 1199 2>&1)
check "second run same day posts nothing" 'echo "$out" | grep -q "already posted" && [ "$(grep -c "^say " "$STATE_DIR/secargs")" = 1 ]'
out=$(python3 -I "$ROOT/tools/post-assign-progress" 77 2>&1)
check "no topic line: nothing posted" 'echo "$out" | grep -q "no topic line"'
# board: off-topic assign-of label refused, on-topic allowed (checked before any gh call)
export BOARD_CONFIG=$T/board.env; echo "REPO=o/r" > "$BOARD_CONFIG"
B="python3 -I $ROOT/tools/board"
out=$($B add Queued "comms app colours" "Plan: paint it" --label assign-of-1199 2>&1); rc=$?
: "$rc"
check "off-topic assign-of refused" '[ $rc = 2 ] && echo "$out" | grep -q "topic of #1199"'
out=$(python3 -I -c "
import importlib.machinery as m, sys
b = m.SourceFileLoader('board', '$ROOT/tools/board').load_module()
print(b.assign_topic_problem(['assign-of-1199'], 'vps ssh step', 'x'), b.assign_topic_problem(['assign-of-5', 'worker-ok'], 'any', ''))" 2>&1)
check "on-topic and untopiced pass" '[ "$out" = "None None" ]'
out=$($B add Queued "comms app colours" "Plan: paint it" --label pin-of-1199 2>&1); rc=$?  # retired-ok: old label still checked
check "old label refused too" '[ $rc = 2 ] && echo "$out" | grep -q "topic of #1199"'
check "daily clock job calls the tool under timeout 90" 'grep -q "timeout 90 .*tools/post-assign-progress\" 1199" "$ROOT/modules/clock/user-jobs.d/post-daily-briefing"'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
