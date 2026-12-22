#!/bin/bash
# Simulated run for #1420 step 7 (#1672): the three failures, end to end,
# in a temp dir with a fake board, fake /proc, fake router history.
#  (a) idle worker with queued cards   -> ALL IDLE alarm + idle minutes
#  (b) lock-held ticks                 -> NO idle alarm (LOW-SUPPLY, SLOW-DISPATCH)
#  (c) running worker, card not in Now -> reaper stops the route
# The real tools are run unchanged: tools/worker-alarm,
# tools/report-idle-minutes, tools/reap-worker-orphans.
# Usage: bash tests/test_p0_1420_simulated_failures.sh
# shellcheck disable=SC2016,SC2034  # checks are eval strings
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
P=0; F=0; OUT=
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
has() { grep -qF -- "$1" <<<"$OUT"; }

# ---- fake world shared by the alarm cases
export STATE_DIR=$T/state ROUTE_DB=$T/routes.db ROUTE_PROC=$T/aproc
export WORKER_STATUS_DIR=$T/ws ROUTE_ENABLED=1 ROUTE_WORKERS=claude2
export ALARM_ENV_FILE=$T/no-wake.env ALARM_PRS_CMD="echo []" ALARM_BUSY_CMD="echo []"
export REVIEW_DIR=$T/reviews ALARM_MERGED_CMD="echo []"
export ROUTE_WORKER_TICKS=$T/ticks.jsonl ROUTE_HISTORY=$T/router-history.jsonl
export ROUTER_HISTORY=$ROUTE_HISTORY
mkdir -p "$STATE_DIR" "$ROUTE_PROC" "$WORKER_STATUS_DIR" "$REVIEW_DIR"
NOW=1000000
# #1999: a logging fake, never the real tools/pain-raise
printf '#!/bin/bash\necho "$*" >>"%s/pain.log"\n' "$T" >"$T/pain-fake"
chmod +x "$T/pain-fake"; export PAIN_CMD=$T/pain-fake
alarm() { OUT=$(ALARM_NOW=$NOW python3 "$D/tools/worker-alarm" 2>&1); RC=$?; }
fresh() { rm -f "$T/pain.log" "$STATE_DIR"/* "$ROUTE_WORKER_TICKS" "$ROUTE_HISTORY"; }
hbq() { printf '{"time": %s, "workers": {"claude2": {"state": "%s"}}, "queued_ok": [%s]}' \
  "$NOW" "$1" "$2" >"$STATE_DIR/router-heartbeat.json"; }
ticks() { # FROM TO STEP STATE QUEUED [WHY]
  python3 - "$ROUTE_WORKER_TICKS" "$@" <<'PY'
import json, sys
p, a, b, step, st, q = sys.argv[1:7]
why = sys.argv[7] if len(sys.argv) > 7 else ""
with open(p, "a") as f:
    for t in range(int(a), int(b) + 1, int(step)):
        f.write(json.dumps({"t": t, "w": "claude2", "state": st, "why": why, "queued_ok": int(q)}) + "\n")
PY
}
hist() { # TIME STATE: one router-history row, worker a in STATE
  echo "{\"time\":$1,\"workers\":{\"a\":{\"state\":\"$2\"}}}" >>"$ROUTE_HISTORY"
}

echo "== (a) idle worker, cards queued"
fresh; NOW=1000000; hbq error "5,6"; alarm
NOW=1000600; hbq error "5,6"; alarm
chk "a1 free worker, 2 cards queued, 10 min: ALL IDLE" 'has "ALL IDLE: 2 startable cards Queued"'
chk "a1 pain: exactly one rca.0021 idle_with_work call" '[ "$(wc -l <"$T/pain.log")" = 1 ] && grep -q -- "--kind idle_with_work --source rca.0021" "$T/pain.log"'
fresh; NOW=1000000; hbq error "5,6"; alarm
NOW=1000300; hbq error "5,6"; alarm
chk "a2 only 5 min: not yet" '! has "ALL IDLE" && [ ! -s "$T/pain.log" ]'
fresh; B=1796857200; NOW=1796860800
hist $B no-cards; hist $((B+300)) no-cards; hist $((B+600)) busy
OUT=$(NOW=$NOW python3 -I "$D/tools/report-idle-minutes" --hours 2)
chk "a3 history: no-cards for 10 min counts 10 idle minutes" 'has "a: 10 min" && has "total: 10 min"'

echo "== (b) lock-held ticks: no false alarm"
fresh; NOW=1005000; hbq no-cards ""
ticks $((NOW-660)) $((NOW-60)) 120 error 0 lock-held; alarm
chk "b1 10 min of lock-held ticks: no LOW-SUPPLY" '! has LOW-SUPPLY && [ $RC = 0 ] && [ ! -s "$T/pain.log" ]'
fresh; NOW=1005000; hbq no-cards ""
ticks $((NOW-3000)) $((NOW-3000)) 1 idle 2; ticks $((NOW-2900)) $((NOW-2400)) 100 error 0 lock-held
ticks $((NOW-2300)) $((NOW-2300)) 1 busy 2
ticks $((NOW-2000)) $((NOW-2000)) 1 idle 2; ticks $((NOW-1900)) $((NOW-1900)) 1 busy 2
ticks $((NOW-1000)) $((NOW-1000)) 1 idle 2; ticks $((NOW-900)) $((NOW-900)) 1 busy 2; alarm
chk "b2 start delayed by a held lock: no SLOW-DISPATCH" '! has SLOW-DISPATCH'
fresh; NOW=1005000; hbq no-cards ""
ticks $((NOW-660)) $((NOW-60)) 120 error 0 other-error; alarm
chk "b3 control: same ticks, another error: LOW-SUPPLY fires" 'has LOW-SUPPLY'
fresh; B=1796857200; NOW=1796860800
hist $B error; hist $((B+300)) error; hist $((B+600)) busy
OUT=$(NOW=$NOW python3 -I "$D/tools/report-idle-minutes" --hours 2)
chk "b4 error rows are not empty-queue idle minutes" 'has "total: 0 min"'

echo "== (c) running worker, card not in Now"
UP=100000; CLK=$(getconf CLK_TCK)
mkproc() { # PID COMM UID PPID SID AGE_S ARGV...
  local d=$T/proc/$1 st=$(( (UP - $6) * CLK ))
  mkdir -p "$d"
  printf '%s (%s) S %s %s %s 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 %s 0 25600\n' "$1" "$2" "$4" "$5" "$5" "$st" >"$d/stat"
  printf 'Name:\t%s\nUid:\t%s\t%s\t%s\t%s\n' "$2" "$3" "$3" "$3" "$3" >"$d/status"
  shift 6; printf '%s\0' "$@" >"$d/cmdline"
}
world() { rm -rf "$T/proc" "$T/rs.log" "$T/rh2.jsonl"; mkdir -p "$T/proc"; echo "$UP.00 1.00" >"$T/proc/uptime"
  mkproc 1 systemd 0 0 1 99999 /usr/lib/systemd/systemd
  mkproc 500 systemd 1000 1 500 99000 /usr/lib/systemd/systemd --user
  mkproc 700 as-worker 1000 500 700 3000 bash /x/tools/as-worker claude3 route-810
  mkproc 702 claude 2003 700 700 3000 claude -p
  printf '%s' "$1" >"$T/board.json"; }
printf '#!/bin/bash\ncat "%s/board.json"\n' "$T" >"$T/board"
printf '#!/bin/bash\necho "$*" >>"%s/rs.log"\n' "$T" >"$T/route-stop"
printf '#!/bin/bash\nexit 0\n' >"$T/as-worker"
chmod +x "$T/board" "$T/route-stop" "$T/as-worker"
reap() { OUT=$(env ROUTE_PROC="$T/proc" ROUTE_WORKERS=claude3 REAP_WORKER_UIDS="claude3=2003" \
  AS_WORKER="$T/as-worker" REAP_BOARD_CMD="$T/board" REAP_ROUTE_STOP="$T/route-stop" \
  ROUTE_HISTORY="$T/rh2.jsonl" REAP_WAIT=1 python3 "$D/tools/reap-worker-orphans" 2>&1); }
world '[{"number":811,"status":"Now"},{"number":810,"status":"Verify"}]'; reap
chk "c1 card 810 is in Verify, route-810 runs: route-stop called for it" \
  'grep -q "^claude3 810 700 " "$T/rs.log" && has "no-card-stop stopped claude3 card #810" && grep -q nocard-stop "$T/rh2.jsonl"'
world '[{"number":811,"status":"Now"},{"number":810,"status":"Now"}]'; reap
chk "c2 control: card 810 is in Now: run kept" '[ ! -e "$T/rs.log" ]'
world '[]'; reap
chk "c3 board shows no Now card (failed read): run kept" '[ ! -e "$T/rs.log" ]'

echo "passed $P, failed $F"
[ "$F" = 0 ]
