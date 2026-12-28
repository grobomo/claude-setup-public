#!/bin/bash
# Test (#3629): the pain-diagnose clock job hands the OLDEST diagnosing case to
# diagnose.process (fake claude, fake sensor, hub stub), counts 4 runs a day,
# and starts itself as a bounded transient user unit.
set -u
# Run alone: a caller (the diagnose unit itself, #3648) may export these.
unset PAIN_DIAGNOSE_INLINE PAIN_CLAUDE_CMD PAIN_SENSOR_DIR \
  PAIN_DIAGNOSE_STATE PAIN_DIAGNOSE_SAY PAIN_INPUTS_DIR HUB_SOCKET \
  HUB_AGENT_TOKEN HUB_TOKEN_FILE SYSTEMD_RUN SYSTEMCTL
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs.d/pain-diagnose
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
T=$(mktemp -d); trap 'kill $SP 2>/dev/null; rm -rf "$T"' EXIT
[ -x "$J" ] && ok "job executable" || no "job missing or not executable"
sed -n 2p "$J" | grep -q '^# Clock user job (#' && ok "line 2 header" || no "line 2 header"
python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); assert m["every"]==1 and m["timeout"]>0' "$J.json" \
  && ok "manifest" || no "manifest"
LIMIT=$(python3 -I -c 'import sys; sys.path.insert(0,sys.argv[1]); import diagnose; print(diagnose.LIMIT_S)' "$R/modules/pain")

# --- transient unit: fake systemd-run / systemctl
cat > "$T/sdrun" <<SH
#!/bin/bash
echo "\$*" > "$T/sdrun.args"
SH
cat > "$T/sctl" <<SH
#!/bin/bash
[ -e "$T/unit-active" ]
SH
chmod +x "$T/sdrun" "$T/sctl"
SYSTEMD_RUN=$T/sdrun SYSTEMCTL=$T/sctl "$J" >"$T/u1" 2>&1
rt=$(grep -o 'RuntimeMaxSec=[0-9]*' "$T/sdrun.args" | cut -d= -f2)
[ -n "$rt" ] && [ "$rt" -gt "$LIMIT" ] && grep -q 'MemoryMax=' "$T/sdrun.args" && grep -q -- '--user' "$T/sdrun.args" \
  && ok "starts a user unit: RuntimeMaxSec $rt > $LIMIT, MemoryMax set" || no "unit args: $(cat "$T/sdrun.args" "$T/u1" 2>&1)"
rm -f "$T/sdrun.args"; touch "$T/unit-active"
SYSTEMD_RUN=$T/sdrun SYSTEMCTL=$T/sctl "$J" >"$T/u2" 2>&1; rc=$?
[ $rc = 0 ] && [ ! -e "$T/sdrun.args" ] && [ "$(wc -l < "$T/u2")" = 1 ] && grep -q 'pain-diagnose: skipped' "$T/u2" \
  && ok "unit running: one skip line, no start" || no "skip: rc=$rc $(cat "$T/u2")"
rm -f "$T/unit-active"

# --- the pass (inline) against the hub stub
python3 -I "$R/modules/hub/stub/hub-stub.py" --socket "$T/hub.sock" --test-mode & SP=$!
for _ in $(seq 100); do [ -S "$T/hub.sock" ] && break; sleep 0.1; done
mkdir -p "$T/sensors" "$T/home/.local/bin"
printf '#!/bin/bash\n[ -e "%s/clear" ]\n' "$T" > "$T/sensors/idle-with-work"; chmod +x "$T/sensors/idle-with-work"
printf '#!/bin/bash\ncat >/dev/null\necho "MARKER-$$-x"\n' > "$T/claude"; chmod +x "$T/claude"
cat > "$T/home/.local/bin/claude" <<SH
#!/bin/bash
echo "\$*" > "$T/claude.argv"
cat >/dev/null
SH
chmod +x "$T/home/.local/bin/claude"
cat > "$T/say" <<SH
#!/bin/bash
printf '%s\n' "\$*" >> "$T/said"
SH
chmod +x "$T/say"
hubpy() { python3 -I - "$R" "$T/hub.sock" "$@"; }
seed() { hubpy "$@" <<'PY'
import sys
sys.path[:0] = [sys.argv[1] + "/tests/harness"]
import hubclient
def call(m, p, b=None): return hubclient.call(sys.argv[2], m, p, b, token="pain.responder")
for fp in sys.argv[3:]:
    c = call("POST", "/pain", {"kind": "idle_with_work", "text": "x", "fingerprint": fp})[1]
    for a, b in zip(["open", "runbook", "verifying"], ["runbook", "verifying", "diagnosing"]):
        call("POST", "/cases/%s/state" % c["id"], {"state": b, "expect": a})
    call("POST", "/_test/advance", {"seconds": 60})
    print(fp, c["id"])
PY
}
states() { hubpy <<'PY'
import sys
sys.path[:0] = [sys.argv[1] + "/tests/harness"]
import hubclient
for c in hubclient.call(sys.argv[2], "GET", "/cases", None, token="pain.responder")[1]["cases"]:
    print(c["id"], c["state"])
PY
}
run() { HOME=$T/home HUB_SOCKET=$T/hub.sock HUB_AGENT_TOKEN=pain.responder PAIN_DIAGNOSE_INLINE=1 \
  PAIN_SENSOR_DIR=$T/sensors PAIN_DIAGNOSE_STATE=$T/state PAIN_DIAGNOSE_SAY=$T/say "$@" "$J" 2>"$T/err"; }

# nothing to do
run env PAIN_CLAUDE_CMD=$T/claude >"$T/o0"; rc=$?
[ $rc = 0 ] && [ "$(wc -l < "$T/o0")" = 1 ] && grep -q 'nothing to do' "$T/o0" && ok "no diagnosing case: one nothing-to-do line" || no "nothing: rc=$rc $(cat "$T/o0" "$T/err")"
# hub down
HOME=$T/home HUB_SOCKET=$T/none.sock HUB_AGENT_TOKEN=x PAIN_DIAGNOSE_INLINE=1 "$J" >"$T/o" 2>"$T/e"; rc=$?
[ $rc = 0 ] && [ "$(wc -l < "$T/e")" = 1 ] && grep -q 'pain-diagnose: skipped' "$T/e" && [ ! -s "$T/o" ] \
  && ok "hub down: one stderr line, exit 0" || no "hub down rc=$rc $(cat "$T/e")"

# two diagnosing cases: only the older one is processed; sensor not cleared -> escalated
seed A B > "$T/ids"
OLD=$(awk '$1=="A"{print $2}' "$T/ids"); NEW=$(awk '$1=="B"{print $2}' "$T/ids")
run env PAIN_CLAUDE_CMD=$T/claude >"$T/o1"; rc=$?
st=$(states)
echo "$st" | grep -q "^$OLD escalated" && echo "$st" | grep -q "^$NEW diagnosing" \
  && ok "two cases: only the older one was diagnosed (escalated); the newer stays" || no "oldest: rc=$rc $st $(cat "$T/o1" "$T/err")"
out=$(sed -n 's/.*Output kept in \(.*\)\.$/\1/p' "$T/said" | head -1)
[ -n "$out" ] && grep -q '^MARKER-' "$out" && ok "escalation text names the file holding the marker line" || no "marker: said=$(cat "$T/said" 2>&1) out=$out"
[ ! -e "$T/state/out/$NEW.out" ] && ok "newer case: no claude run" || no "newer case ran"

# sensor clears -> closed
touch "$T/clear"
run env PAIN_CLAUDE_CMD=$T/claude >"$T/o2"
states | grep -q "^$NEW closed" && ok "sensor clears: the case is closed" || no "close: $(states) $(cat "$T/o2" "$T/err")"
rm -f "$T/clear"

# cap: 4 runs counted for the day -> no run, one cap line
day=$(hubpy <<'PY'
import sys
sys.path[:0] = [sys.argv[1] + "/tests/harness"]
import hubclient
print(int(hubclient.call(sys.argv[2], "GET", "/time", None, token="pain.responder")[1]["now"] // 86400))
PY
)
seed C >/dev/null
echo "$day 4" > "$T/state/runs"
run env PAIN_CLAUDE_CMD=$T/claude >"$T/o3"; rc=$?
[ $rc = 0 ] && [ "$(wc -l < "$T/o3")" = 1 ] && grep -q 'pain-diagnose: cap' "$T/o3" && [ "$(ls "$T/state/out" | wc -l)" = 2 ] \
  && ok "4 runs counted: no run, one cap line" || no "cap: rc=$rc $(cat "$T/o3") $(ls "$T/state/out")"
echo "$((day - 1)) 4" > "$T/state/runs"
run env PAIN_CLAUDE_CMD=$T/claude >"$T/o4"
[ "$(ls "$T/state/out" | wc -l)" = 3 ] && ok "yesterday's count does not block" || no "old day count blocked"

# default command: claude -p with the read-only tools
rm -f "$T/claude.argv"; seed D >/dev/null
run env -u PAIN_CLAUDE_CMD >"$T/o5"
[ "$(cat "$T/claude.argv" 2>/dev/null)" = "-p --allowedTools Read,Grep,Glob" ] && ok "default: claude -p --allowedTools Read,Grep,Glob" || no "default cmd: $(cat "$T/claude.argv" 2>&1)"
exit $fail
