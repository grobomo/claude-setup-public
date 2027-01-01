#!/bin/bash
# shellcheck disable=SC2034,SC2016  # eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4827: a plan that already ran is a logged hold: queue-ask exit 0,
# run-queue-ask.sh logs ok, no FAILED line, no alert.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ck() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
# the real queue-ask paths: 17d/17f of the big test cover exit codes
ck "queue_ask has no die on a used plan" '! sed -n "/^def queue_ask/,/^def say_text/p" "$D/tools/approval-queue" | grep -q "die(f\"no ask: {used}\")"'
# the real text run-queue-ask sees, from the real approval-queue path
cat > "$T/aq" <<'G'
#!/usr/bin/env python3
print("hold: no ask, check-sudo-plan-fresh: this plan already ran (window w1).")
G
ck "queue_ask prints the hold line" 'sed -n "/^def queue_ask/,/^def say_text/p" "$D/tools/approval-queue" | grep -q "hold: no ask, {used}"'
chmod +x "$T/aq"
cat > "$T/sec" <<'G'
#!/bin/sh
echo alert >> "$STATE_DIR/alerts"
G
chmod +x "$T/sec"; mkdir "$T/st"
APPROVAL_QUEUE_CMD=$T/aq SECRETARY=$T/sec STATE_DIR=$T/st REPO=o/r \
  sh "$D/modules/claude/continuous-work/run-queue-ask.sh" 2>&1; rc=$?
ck "run-queue-ask exit 0" '[ $rc -eq 0 ]'
ck "log says ok, no FAILED" 'grep -q "queue-ask: ok: hold" "$T/st/queue-ask.log" && ! grep -q FAILED "$T/st/queue-ask.log"'
ck "no alert" '[ ! -e "$T/st/alerts" ]'
ck "exit-0 hold asserted in the ask test" 'grep -q "17d queue-ask, plan already ran: exit 0" "$D/tests/test_approval_queue_ask.sh"'
exit $fail
