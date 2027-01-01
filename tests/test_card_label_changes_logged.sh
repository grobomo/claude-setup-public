#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# test_card_label_changes_logged.sh (#4668): every code line in tools/ and
# modules/ that edits card labels must be in a file that logs the change
# (calls log-card-label-change) or in the KNOWN list below with its count.
# A new direct label edit in a tool fails here until it logs, or is listed.
# Also checks log-card-label-change writes one JSON line.
cd "$(dirname "$0")/.." || exit 1
fail=0
ok() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
# FILE COUNT  (known direct edits, not logged yet; follow-up to #4668)
KNOWN="tools/board 5
tools/check-main-red 1
tools/unblock-cards 1
tools/migrate-assign-names 1
tools/route-act 3
tools/secretary 2
tools/route-start 2
tools/report-l1-dispatch 2
modules/claude/continuous-work/keep-working-on-stop.py 2
modules/claude/daily-reflection/label-issue-types.py 2
modules/monitoring/leak-scan/scan-all-repos-for-leaks.py 1
modules/monitoring/repo-fingerprints/check-repo-fingerprints.py 1
modules/runner/p0_step.py 1
modules/l1-support/triage-issue-with-l1 3"
ROOTS=${LABEL_SCAN_ROOTS:-tools modules}
# shellcheck disable=SC2086
found=$(git ls-files -z -- $ROOTS | xargs -0 grep -cE -- '--(add|remove)-label' 2>/dev/null |
  grep -v ':0$' | grep -vE '(^|/)tests?/|\.md:|^tools/local-tests\.d/' |
  sed 's/:\([0-9]*\)$/ \1/')
while read -r f c; do
  [ -n "$f" ] || continue
  if grep -q 'log-card-label-change' "$f"; then
    ok "$f logs its label edits"; continue
  fi
  k=$(printf '%s\n' "$KNOWN" | awk -v f="$f" '$1==f {print $2}')
  if [ -z "$k" ]; then
    bad "$f edits labels ($c lines) without log-card-label-change"
  elif [ "$c" -gt "$k" ]; then
    bad "$f has $c label-edit lines, known $k: log the new one"
  else
    ok "$f known ($c <= $k)"
  fi
done <<< "$found"
# logger
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
STATE_DIR=$T LABEL_CHANGE_WHO=t tools/log-card-label-change 42 \
  removed manager "a test" || bad "logger exit $?"
if python3 -I -c '
import json,sys
r=[json.loads(l) for l in open(sys.argv[1])]
assert r==[dict(time=r[0]["time"],card=42,removed="manager",who="t",
  why="a test")], r' "$T/card-label-changes.jsonl"; then ok "logger writes one JSON line"; else bad "logger line wrong"; fi
STATE_DIR=$T tools/log-card-label-change x moved y z 2>/dev/null
if [ $? = 2 ]; then ok "bad args exit 2"; else bad "bad args refused not"; fi
# route-act relabel logs both label changes (stub gh, temp state)
mkdir -p "$T/r" "$T/h"
printf '#!/bin/sh\necho "$*" >> "%s/gh.log"\n' "$T" > "$T/gh"
chmod +x "$T/gh"
printf 'REPO=o/r\n' > "$T/cfg"
HOME=$T/h STATE_DIR=$T/r GH=$T/gh BOARD_CONFIG=$T/cfg \
  tools/route-act relabel 7 >/dev/null 2>&1 || bad "relabel exit $?"
if python3 -I -c '
import json,sys
r=[json.loads(l) for l in open(sys.argv[1])]
k=[(x["card"],x.get("removed"),x.get("added")) for x in r]
assert k==[(7,"manager",None),(7,None,"worker-ok")], k
' "$T/r/card-label-changes.jsonl" 2>/dev/null; then
  ok "route-act relabel logs both changes"
else bad "route-act relabel log missing"; fi
exit $fail
