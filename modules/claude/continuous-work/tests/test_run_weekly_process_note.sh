#!/bin/bash
# Tests for run-weekly-process-note.sh (#517): fake draft tool, fake
# secretary, temp STATE_DIR. No network.
# shellcheck disable=SC2016,SC2034
D=$(cd "$(dirname "$0")/.." && pwd)
W=${W:-$D/run-weekly-process-note.sh}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
cat > "$T/draft" <<'F'
import os, sys
if os.environ.get("F_FAIL"): print("gh: boom", file=sys.stderr); sys.exit(2)
print(os.environ.get("F_BODY", "DRAFT BODY line"))
F
cat > "$T/sec" <<'F'
import os, sys
open(os.environ["T"] + "/sec.ran", "a").write("\x1f".join(sys.argv[1:]) + "\n")
F
export T DRAFT=$T/draft SECRETARY=$T/sec STATE_DIR=$T/st LOG=$T/st/w.log WEEK=2026-W51
n() { [ -f "$T/sec.ran" ] && wc -l < "$T/sec.ran" || echo 0; }
sh "$W"; rc=$?
check "1 normal: rc 0, one alert item with the draft body" '[ $rc -eq 0 ] && [ "$(n)" = 1 ] && grep -q "^add-local.alert.Weekly process note draft: review and post on #239.DRAFT BODY line" $T/sec.ran'
sh "$W"; rc=$?
check "2 same week again: rc 0, no new item" '[ $rc -eq 0 ] && [ "$(n)" = 1 ]'
WEEK=2026-W52 sh "$W"
check "3 next week: a new item" '[ "$(n)" = 2 ]'
WEEK=2027-W01 F_FAIL=1 sh "$W"; rc=$?
check "4 draft fails: failure alert, rc 1, week not marked" '[ $rc -eq 1 ] && [ "$(n)" = 3 ] && tail -n 1 $T/sec.ran | grep -q "FAILED.*boom" && [ "$(cat $T/st/weekly-note-week)" = 2026-W52 ]'
WEEK=2027-W01 F_BODY="" sh "$W"; rc=$?
check "5 draft prints nothing: alert, rc 1" '[ $rc -eq 1 ] && [ "$(n)" = 4 ] && tail -n 1 $T/sec.ran | grep -q FAILED'
touch "$T/st/STOP-ALL"
WEEK=2027-W02 sh "$W"; rc=$?
check "6 STOP-ALL: nothing, rc 0" '[ $rc -eq 0 ] && [ "$(n)" = 4 ]'
check "7 units: timer is Monday 08:00 Chicago, persistent" 'grep -q "^OnCalendar=Mon .*08:00:00 America/Chicago" $D/weekly-process-note.timer && grep -q "^Persistent=true" $D/weekly-process-note.timer'
if command -v systemd-analyze >/dev/null; then
  U=$T/u; mkdir -p "$U"
  sed "s|%h/claude-setup/modules/claude/continuous-work|$D|" "$D/weekly-process-note.service" > "$U/weekly-process-note.service"
  cp "$D/weekly-process-note.timer" "$U/"
  out=$(systemd-analyze verify "$U/weekly-process-note.service" "$U/weekly-process-note.timer" 2>&1)
  check "8 systemd-analyze verify clean" '! echo "$out" | grep -qi "weekly-process-note.*\(error\|invalid\|failed\)"'
fi
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
