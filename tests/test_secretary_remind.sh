#!/bin/bash
# Tests for `secretary remind`: a reminder is queued now but hidden from
# next/watch/status until it is due; it posts an [L1 secretary] note on the
# issue. Fake gh (records POSTs), no network.
# shellcheck disable=SC2016
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'G'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
if "POST" in a:
    path = [x for x in a if x.startswith("repos/")][0]
    body = [x for x in a if x.startswith("body=")][0][5:]
    with open(os.environ["POSTS"], "a") as f:
        f.write(path + " " + body + "\n")
    print("{}"); sys.exit(0)
print("[]")
G
chmod +x "$T/gh"
export CLAUDE_AGENT=claude GH=$T/gh POSTS=$T/posts REPO=o/r SECRETARY_DB=$T/s.db BOARD_CMD=
touch "$POSTS"
S="python3 -I $ROOT/tools/secretary"

out=$($S remind '#6' 2099-01-01 "review SELinux denials" 2>&1)
check "remind in the future is accepted" '[ $? -eq 0 ] && echo "$out" | grep -q "2099-01-01"'
out=$($S next 2>&1)
check "future reminder is not given by next" 'echo "$out" | grep -q "nothing waiting"'
out=$($S status 2>&1)
check "status counts it as a reminder, not waiting" 'echo "$out" | grep -q "waiting 0" && echo "$out" | grep -q "reminders 1"'
out=$(WATCH_MAX=1 WATCH_SECS=0.2 $S watch 2>&1)
check "watch is silent about a future reminder" '! echo "$out" | grep -q "waiting, first"'
out=$($S reminders 2>&1)
check "reminders lists it with issue and text" 'echo "$out" | grep -q "o/r#6" && echo "$out" | grep -q "review SELinux denials"'
$S relay >/dev/null 2>&1
out=$(cat "$POSTS")
check "a [L1 secretary] note about the reminder goes to the issue (#421)" 'echo "$out" | grep -q "repos/o/r/issues/6/comments \[L1 secretary\] Reminder set"'

out=$($S remind '#7' 2000-01-01T08:30 "past due" 2>&1)
check "past date is refused" '[ $? -ne 0 ] && echo "$out" | grep -qi "past"'
out=$($S remind '#7' 2099-13-40 "bad" 2>&1)
check "bad date is refused" '[ $? -ne 0 ] && echo "$out" | grep -qi "date"'
out=$($S remind 7 2099-01-01 "x" 2>&1)
check "issue must be written #N or OWNER/NAME#N" '[ $? -ne 0 ]'
out=$($S remind '#7' 2099-01-01 2>&1)
check "text is required" '[ $? -ne 0 ]'

# Make it due: move the due time into the past (as time passing would).
python3 -I - "$SECRETARY_DB" <<'P'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1]); c.execute("UPDATE items SET due='2000-01-01T00:00:00Z' WHERE kind='reminder'"); c.commit()
P
out=$(WATCH_MAX=1 WATCH_SECS=0.2 $S watch 2>&1)
check "watch announces a due reminder" 'echo "$out" | grep -q "o/r#6 reminder"'
python3 -I - "$SECRETARY_DB" <<'Q'
import sqlite3, sys, datetime
c = sqlite3.connect(sys.argv[1]); d = (datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(minutes=3)).strftime("%Y-%m-%dT%H:%M:%SZ")
c.execute("UPDATE items SET due=?, created='2000-01-01T00:00:00Z' WHERE kind='reminder'", (d,)); c.commit()
Q
out=$($S status 2>&1)
check "a due reminder ages from its due time, not when it was set" 'echo "$out" | grep -q "oldest 3 min"'
out=$($S next 2>&1)
check "next gives the due reminder with its text" 'echo "$out" | grep -q "o/r#6 reminder" && echo "$out" | grep -q "review SELinux denials"'
id=$(echo "$out" | sed -n 's/^ITEM \([0-9]*\).*/\1/p')
out=$($S "done" "$id" 2>&1)
check "a reminder closes like any item" 'echo "$out" | grep -q "item $id done"'

out=$($S remind 'x/y#3' 2099-02-03T14:00 "other repo" 2>&1)
check "OWNER/NAME#N picks the repo" 'echo "$out" | grep -q "x/y#3"'

# #2715: the reminder note is posted too, so the deny-list applies
ob() { python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT COUNT(*) FROM outbox WHERE repo=? AND issue=?",(sys.argv[2],int(sys.argv[3]))).fetchone()[0])' "$SECRETARY_DB" "$1" "$2"; }
out=$(PII_DENYLIST=secretword-xyz $S remind 'x/y#4' 2099-02-03T14:00 "see SecretWord-XYZ/board" 2>&1); export rc=$?
check "deny-list word in a reminder to a public repo: exit 2, nothing queued (#2715)" '[ $rc -eq 2 ] && [ "$(ob x/y 4)" = 0 ] && [[ "$out" == *"deny-list word"* ]]'
out=$(PII_DENYLIST=secretword-xyz $S remind 'x/y#4' 2099-02-03T14:00 "a clean note" 2>&1); export rc=$?
check "clean reminder text still queues (#2715)" '[ $rc -eq 0 ] && [ "$(ob x/y 4)" = 1 ]'

echo "secretary remind: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
