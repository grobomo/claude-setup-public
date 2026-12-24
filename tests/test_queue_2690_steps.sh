#!/bin/bash
# shellcheck disable=SC2034  # eval strings
# wiki/queue/2690.steps (#2690): pins the clock code the root tick
# loads. Uses tools/check-steps-pins (import closure) and runs the
# pinned files alone, like the live /opt tree.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
S=wiki/queue/2690.steps
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
for f in jobs.py tick.py mirror.py; do
  ok "modules/clock/$f is pinned" "grep -q '^gsu-file modules/clock/$f /opt/claude-setup/modules/clock/$f ' $D/$S"
done
ok "client_env.py is pinned" "grep -q '^gsu-file modules/hub/client_env.py /opt/claude-setup/modules/hub/client_env.py ' $D/$S"
out=$(python3 -I "$D/tools/check-steps-pins" --root "$D" "$D/$S" 2>&1); rc=$?
ok "every import of the pinned files is pinned (rc $rc)" '[ $rc = 0 ]'
# dropping one pin must fail the import check
for drop in mirror.py client_env.py; do
  mkdir -p "$T/w/wiki/queue"; grep -v "/$drop " "$D/$S" > "$T/w/$S"
  out=$(python3 -I "$D/tools/check-steps-pins" --root "$D" "$T/w/$S" 2>&1); rc=$?
  ok "unpinned $drop is caught (rc $rc)" '[ $rc = 1 ]'
done
# the pinned files alone run a tick against a stub hub-less socket
G=$T/opt; while read -r f; do mkdir -p "$G/$(dirname "$f")"; cp -p "$D/$f" "$G/$f"; done < <(awk '$1=="gsu-file"{print $2}' "$D/$S")
out=$(HUB_SOCK=$T/none.sock HUB_TOKEN=clock HUB_MIRROR=$T/m.json python3 -I "$G/modules/clock/tick.py" 2>&1); rc=$?
ok "pinned tick.py runs, hub down is rc 1, no import error (rc $rc)" '[ $rc = 1 ] && ! printf "%s" "$out" | grep -q "Traceback\|ModuleNotFound"'
out=$(cd "$T" && python3 -I -c "
import sys; sys.path.insert(0,'$G/modules/clock'); import jobs" 2>&1); rc=$?
ok "pinned jobs.py imports (rc $rc)" '[ $rc = 0 ]'
ok "clock.service is oneshot loading /opt tick.py" "grep -q '^Type=oneshot' $D/modules/clock/clock.service && grep -q 'ExecStart=.*-I /opt/claude-setup/modules/clock/tick.py' $D/modules/clock/clock.service"
[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
