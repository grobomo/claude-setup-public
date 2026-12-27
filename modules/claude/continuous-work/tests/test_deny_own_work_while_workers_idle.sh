#!/bin/bash
# Tests deny-own-work-while-workers-idle.py (#3535): with a due
# LOW-SUPPLY line the manager's own work is denied, feeding work is
# allowed; delegate + pending follow-up releases; no line, a worker
# account, headless and break-glass allow; a failing alarm allows.
# "Due" = what `worker-alarm show` prints (a stub here; "shown" stays
# 0 as live, where only `check` sets it). Temp dir, never real state.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
H=${1:-$D/deny-own-work-while-workers-idle.py}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/state IDLE_GATE_REPO=$T/repo
export CLAUDE_AGENT=claude IDLE_GATE_HEADLESS=0
export FOLLOWUP_DIR=$STATE_DIR/follow-up
unset ALARM_STATE BREAK_GLASS_FILE IDLE_GATE_FLAG
mkdir -p "$STATE_DIR" "$IDLE_GATE_REPO/wiki" "$FOLLOWUP_DIR"
now=$(date +%s); start=$((now - 1200))
export IDLE_GATE_NOW=$now
A=$STATE_DIR/worker-alarm.json
S=$T/show.out
printf '#!/bin/sh\n[ -f "%s" ] || exit 1\ncat "%s"\n' "$S" "$S" > "$T/wa"
chmod +x "$T/wa"; export IDLE_GATE_ALARM=$T/wa
alarm() { # 1 = show prints LOW-SUPPLY, 0 = prints no idle line
  printf '{"seen":{"flow:lowsupply":{"first":%s,"shown":0}},"ack":{}}' \
    "$start" > "$A"
  if [ "$1" = 1 ]; then echo "LOW-SUPPLY: 0 startable cards (20 min)"
  else echo "w1 HUNG: #5 no new step for 20 min"; fi > "$S"; }
fail=0
call() { # tool json-input -> "rc|stderr"
  local e; e=$(python3 -c 'import json,sys;print(json.dumps({"tool_name":sys.argv[1],"tool_input":json.loads(sys.argv[2])}))' "$1" "$2" \
    | python3 -I "$H" 2>&1 >/dev/null); echo "$?|$e"; }
chk() { # want tool input [grep]
  local r; r=$(call "$2" "$3")
  if [ "${r%%|*}" = "$1" ] && { [ -z "${4:-}" ] || grep -q "$4" <<<"$r"; }; then
    echo "ok   $1 $2 $3"
  else echo "FAIL want $1: $2 $3 -> $r"; fail=1; fi; }
b() { python3 -c 'import json,sys;print(json.dumps({"command":sys.argv[1]}))' "$1"; }
ED="{\"file_path\":\"$IDLE_GATE_REPO/wiki/x.md\",\"old_string\":\"a\",\"new_string\":\"b\"}"

echo "== real worker-alarm due(): shown 0, past threshold = due"
WA=$D/../../../tools/worker-alarm
if python3 -I - "$WA" "$now" "$start" <<'PY'
import importlib.machinery as m, importlib.util as u, sys
L = m.SourceFileLoader("wa", sys.argv[1])
mod = u.module_from_spec(u.spec_from_loader("wa", L)); L.exec_module(mod)
now, first = int(sys.argv[2]), int(sys.argv[3])
st = {"seen": {"flow:lowsupply": {"first": first, "shown": 0}}, "ack": {}}
a = {"flow:lowsupply": (600, "LOW-SUPPLY: 0 startable")}
sys.exit(0 if mod.due(now, a, st, 30) else 1)
PY
then echo "ok   due() counts a shown-0 key"
else echo "FAIL due() skipped a shown-0 key"; fail=1; fi
echo "== show prints LOW-SUPPLY (shown 0): own work denied"
alarm 1
chk 2 Bash "$(b 'tests/harness run')" LOW-SUPPLY
chk 2 Bash "$(b 'cd r && bash tests/test_x.sh')" LOW-SUPPLY
chk 2 Bash "$(b 'timeout 60 podman run --rm x')" LOW-SUPPLY
chk 2 Edit "$ED" LOW-SUPPLY
chk 2 Write "{\"file_path\":\"$IDLE_GATE_REPO/n.py\",\"content\":\"\"}"
echo "== same state: feeding work allowed"
chk 0 Bash "$(b 'tools/delegate "add a check for x"')"
chk 0 Bash "$(b 'tools/follow-up add --card 1 --claim c --check true --due 2099-01-01T00:00:00Z')"
chk 0 Bash "$(b 'tools/secretary say "#1" hi')"
chk 0 Bash "$(b 'tools/approve-pr 12 ok')"
chk 0 Bash "$(b 'echo "podman tests/harness"')"
chk 0 Read "{\"file_path\":\"$IDLE_GATE_REPO/wiki/x.md\"}"
chk 0 Edit "{\"file_path\":\"$T/elsewhere.md\"}"
echo "== delegate row since start + follow-up not due: released"
echo "{\"key\":\"dl-1\",\"t\":$((start - 5))}" > "$STATE_DIR/delegate.jsonl"
printf 'card=1\ndue=2099-01-01T00:00:00Z\nposted=0\n' > "$FOLLOWUP_DIR/fu-a.rec"
chk 2 Edit "$ED"   # delegate row is older than the alarm
echo "{\"key\":\"dl-2\",\"t\":$((start + 5))}" >> "$STATE_DIR/delegate.jsonl"
chk 0 Edit "$ED"
printf 'card=1\ndue=2000-01-01T00:00:00Z\nposted=0\n' > "$FOLLOWUP_DIR/fu-a.rec"
chk 2 Edit "$ED"   # follow-up already due
printf 'card=1\ndue=2099-01-01T00:00:00Z\nposted=1\n' > "$FOLLOWUP_DIR/fu-a.rec"
chk 2 Edit "$ED"   # follow-up already posted
rm -f "$FOLLOWUP_DIR"/fu-*.rec "$STATE_DIR/delegate.jsonl"
echo "== no due line, worker account, headless: allowed"
alarm 0; chk 0 Edit "$ED"
echo '{"seen":{},"ack":{}}' > "$A"; chk 0 Edit "$ED"
alarm 1
CLAUDE_AGENT=claude3 chk 0 Edit "$ED"
IDLE_GATE_HEADLESS=1 chk 0 Edit "$ED"
echo "== break-glass allows and logs one line"
G=$STATE_DIR/break-glass-idle-gate; L=$STATE_DIR/break-glass.log
printf 'reason: user asked\nexpires: %s\n' $((now + 600)) > "$G"
chk 0 Edit "$ED"
n=$(grep -c 'idle-first gate' "$L" 2>/dev/null)
if [ "$n" = 1 ]; then echo "ok   one break-glass.log line"
else echo "FAIL break-glass.log lines: $n"; fail=1; fi
printf 'reason: x\nexpires: %s\n' $((now - 5)) > "$G"
chk 2 Edit "$ED"   # expired flag
rm -f "$G"
echo "== state unreadable: still denied (start = now)"
echo 'not json' > "$A"; chk 2 Edit "$ED" LOW-SUPPLY
echo "== worker-alarm fails or is missing: allowed"
rm -f "$S"; chk 0 Edit "$ED"
IDLE_GATE_ALARM=$T/nope chk 0 Edit "$ED"
exit $fail
