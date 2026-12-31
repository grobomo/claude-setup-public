#!/bin/bash
# tools/worker-alarm: host busy and LOW-BUSY.
# Split from test_worker_alarm.sh (shellcheck cap, #1994).
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# shellcheck source=tests/worker-alarm-lib.sh
. "$(dirname "$0")/worker-alarm-lib.sh"

echo "== host busy (#1403)"
echo "[]" >"$T/prs.json"
printf 'USER %%CPU ELAPSED COMMAND\nburn 99.0 05:00 stress\nroot 40.5 1-02:00:00 python3\nw2 10.0 00:10 node\nx 1.0 00:01 other\n' >"$T/ps.txt"
export ALARM_PS_CMD="cat $T/ps.txt"
echo "9.40 8.00 6.00 1/200 99" >"$T/loadavg"; export ROUTE_LOADAVG=$T/loadavg
reset; hb host-busy; run; NOW=$((T0+540)); hb host-busy; run
chk "H1 host-busy 9 min: quiet" '[ -z "$OUT" ]'
NOW=$((T0+660)); hb host-busy; run
chk "H2 11 min: one HOST-BUSY line with age and load" '[ "$(grep -c HOST-BUSY <<<"$OUT")" = 1 ] && has "HOST-BUSY claude2 11m load 9.4"'
chk "H3 names top 3 CPU users, not the 4th" 'has "burn 99.0% stress 05:00" && has "root 40.5% python3" && has "w2 10.0% node" && ! has "other"'
NOW=$((T0+700)); hb host-busy; run
chk "H4 repeat within REPEAT_MIN: quiet" '[ -z "$OUT" ]'
NOW=$((T0+700+1800)); hb host-busy; run
chk "H5 after REPEAT_MIN: again" 'has "HOST-BUSY claude2 41m"'
NOW=$((T0+700+1900)); hb busy; run; run show
chk "H6 state clears: line clears" '[ -z "$OUT" ]'
NOW=$((T0+7000)); hb host-busy; run; NOW=$((T0+7300)); hb host-busy; run
chk "H7 new episode restarts the clock: 5 min quiet" '[ -z "$OUT" ]'
run ack claude2 30; NOW=$((T0+7700)); hb host-busy; run
chk "H8 ack snoozes it" '[ -z "$OUT" ]'
reset; hbq host-busy "5"; run; NOW=$((T0+660)); hbq host-busy "5"; run
chk "H9 ALL IDLE too: one merged line, no double alarm" '[ "$(wc -l <<<"$OUT")" = 1 ] && has "ALL IDLE: 1 startable" && has "HOST-BUSY claude2 11m load 9.4" && has "burn"'
reset; hb host-busy "" 600; run
chk "H10 stale heartbeat: only ROUTER DEAD" 'has "ROUTER DEAD" && ! has "HOST-BUSY"'

echo "== LOW-BUSY (#1404)"
# lb QOK: heartbeat, claude2 busy-state, QOK = queued_ok list
lb() { printf '{"time": %s, "queued_ok": [%s], "workers": {"claude2": {"state": "busy", "cards": []}}}' \
  "$NOW" "$1" >"$STATE_DIR/router-heartbeat.json"; }
busy() { printf '[{"worker":"claude2","host":"local","busy":%s,"causes":[["waiting-ci",50],["idle",90],["fix",10]]}]' "$1" >"$T/busy.json"; }
rm -f "$STATE_DIR"/worker-alarm.json.busy
reset; busy 49; lb 7; run show   # queue seen first now: not yet 3 h
chk "L0 queued under 3 h: no line" '! has LOW-BUSY'
NOW=$((T0+11000)); lb 7; run show
chk "L1 49% queued 3 h: line with top 2 causes" 'has "LOW-BUSY claude2 49% 3h (idle 90m, waiting-ci 50m)"'
chk "L2 only the top 2 causes" '! has "fix 10m"'
NOW=$((T0+11100)); lb 7; run
chk "L3 check prints it too and exits 1 (#1489)" 'has "LOW-BUSY claude2 49%" && [ $RC = 1 ]'
grep -c "LOW-BUSY claude2 49% 3h (idle 90m, waiting-ci 50m)$" "$STATE_DIR/worker-alarm.log" | grep -qx 1 && ok "L4 one log line per 6 h" || no "L4 one log line per 6 h"
reset; busy 79; lb 7; run show; NOW=$((T0+11000)); lb 7; run show
chk "L5a 79%: fires (limit 80, was 50)" 'has "LOW-BUSY claude2 79%"'
reset; busy 81; lb 7; run show; NOW=$((T0+11000)); lb 7; run show
chk "L5 81%: none" '! has LOW-BUSY'
reset; busy 80; lb 7; run show; NOW=$((T0+11000)); lb 7; run show
chk "L5b exactly 80%: none (under 80 only)" '! has LOW-BUSY'
reset; busy 49; lb ""; run show; NOW=$((T0+11000)); lb ""; run show
chk "L6 cards not queued: none" '! has LOW-BUSY'
reset; busy 49; lb 7; run show; NOW=$((T0+5000)); lb ""; run show; NOW=$((T0+11000)); lb 7; run show
chk "L7 queue emptied in the window: none" '! has LOW-BUSY'
# #1409: the empty queue is seen by a `check` run (not `show`), or while the router is stale/off
reset; busy 49; lb 7; run show; NOW=$((T0+5000)); lb ""; run; NOW=$((T0+11000)); lb 7; run show
chk "L7b queue emptied at a check run between two show runs: none (#1409)" '! has LOW-BUSY'
reset; busy 49; lb 7; run show; NOW=$((T0+5000)); lb 7; ROUTE_ENABLED=0 run; NOW=$((T0+11000)); lb 7; run show
chk "L7c router off between two show runs: stamp cleared, none (#1409)" '! has LOW-BUSY'
# unreadable: never LOW-BUSY, two reads in a row -> one UNREADABLE line
reset; printf '[{"worker":"claude2","host":"h1","unreadable":true}]' >"$T/busy.json"
lb 7; run show
chk "L8 unreadable once: no line" '! has UNREADABLE && ! has LOW-BUSY'
NOW=$((T0+400)); lb 7; run show
chk "L9 unreadable twice: one UNREADABLE h1 line" 'has "UNREADABLE h1" && [ "$(grep -c UNREADABLE <<<"$OUT")" = 1 ] && ! has LOW-BUSY'
# merged with ALL IDLE
reset; rm -f "$STATE_DIR"/*.busy; busy 30
printf '{"time": %s, "queued_ok": [7], "workers": {"claude2": {"state": "idle", "cards": []}}}' "$NOW" >"$STATE_DIR/router-heartbeat.json"; run show
NOW=$((T0+11000)); printf '{"time": %s, "queued_ok": [7], "workers": {"claude2": {"state": "idle", "cards": []}}}' "$NOW" >"$STATE_DIR/router-heartbeat.json"; run show
chk "L10 with ALL IDLE: one line" 'has "ALL IDLE" && has "LOW-BUSY claude2 30%" && [ "$(grep -c "LOW-BUSY\|ALL IDLE" <<<"$OUT")" = 1 ]'
# #1521: a shared fleet-wide top cause -> one fleet line
export ROUTE_WORKERS="claude2 claude4 claude5"
lbn() { printf '{"time": %s, "queued_ok": [7], "workers": {"claude2": {"state": "busy", "cards": []}, "claude4": {"state": "busy", "cards": []}, "claude5": {"state": "busy", "cards": []}}}' "$NOW" >"$STATE_DIR/router-heartbeat.json"; }
lbfleet() { printf '[{"worker":"claude2","busy":40,"causes":[["p0-standby/B,C",100],["idle",5]]},{"worker":"claude4","busy":30,"causes":[["p0-standby/B,C",110]]},{"worker":"claude5","busy":20,"causes":{"%s":120,"idle":3}}]' "$1" >"$T/busy.json"; }
reset; rm -f "$STATE_DIR"/*.busy; lbfleet "p0-standby/D"; lbn; run show; NOW=$((T0+11000)); lbn; run show
chk "L11 3 workers p0-standby: 1 fleet line" 'has "LOW-BUSY fleet: claude2,claude4,claude5 p0-standby 330m" && [ "$(grep -c LOW-BUSY <<<"$OUT")" = 1 ]'
reset; rm -f "$STATE_DIR"/*.busy; printf '[{"worker":"claude2","busy":40,"causes":[["p0-standby/B",100]]},{"worker":"claude4","busy":30,"causes":[["host-busy",110]]}]' >"$T/busy.json"; lbn; run show; NOW=$((T0+11000)); lbn; run show
chk "L12 1 p0-standby + 1 host-busy: 2 lines" 'has "LOW-BUSY claude2 40%" && has "LOW-BUSY claude4 30%" && ! has "fleet" && [ "$(grep -c LOW-BUSY <<<"$OUT")" = 2 ]'
reset; rm -f "$STATE_DIR"/*.busy; lbfleet "host-busy"; lbn; run show; NOW=$((T0+11000)); lbn; run show
chk "L13 2 fleet + 1 host-busy: fleet line + own line" 'has "LOW-BUSY fleet: claude2,claude4 p0-standby 210m" && has "LOW-BUSY claude5 20%" && [ "$(grep -c LOW-BUSY <<<"$OUT")" = 2 ]'
reset; rm -f "$STATE_DIR"/*.busy; printf '[{"worker":"claude2","busy":40,"causes":[["merge-backlog/p0-standby",100]]},{"worker":"claude4","busy":30,"causes":[["merge-backlog/no-cards",110]]}]' >"$T/busy.json"; lbn; run show; NOW=$((T0+11000)); lbn; run show
chk "L14 #1538 merge-backlog fleet line names the fix" 'has "LOW-BUSY fleet: claude2,claude4 merge-backlog 210m: workable cards wait on an open PR, fix MERGE BACKLOG first" && [ "$(grep -c LOW-BUSY <<<"$OUT")" = 1 ]'
# #1573: a worker busy at every tick of the last 15 min drops out
wt() { python3 -c 'import json,sys
p,w,a,b,st=sys.argv[1:6]
with open(p,"a") as f:
    for t in range(int(a),int(b)+1,60): f.write(json.dumps({"t":t,"w":w,"state":st,"why":"","queued_ok":3})+"\n")' "$ROUTE_WORKER_TICKS" "$@"; }
rb() { export ROUTE_WORKER_TICKS=$T/rticks.jsonl; rm -f "$ROUTE_WORKER_TICKS"; reset; rm -f "$STATE_DIR"/*.busy; printf '[{"worker":"claude2","busy":40,"causes":[["p0-standby/B",100]]},{"worker":"claude4","busy":30,"causes":[["p0-standby/C",110]]}]' >"$T/busy.json"; lbn; run show; NOW=$((T0+11000)); lbn; }
rb; wt claude2 $((NOW-1200)) $((NOW-60)) busy; wt claude4 $((NOW-1200)) $((NOW-60)) busy; run show
chk "RB1 both busy 20 min: no LOW-BUSY line, still logged" '! has LOW-BUSY && grep -q "LOW-BUSY fleet: claude2,claude4" "$STATE_DIR/worker-alarm.log"'
rb; wt claude2 $((NOW-1200)) $((NOW-60)) busy; wt claude4 $((NOW-1200)) $((NOW-360)) busy; wt claude4 $((NOW-300)) $((NOW-300)) idle; wt claude4 $((NOW-240)) $((NOW-60)) busy; run show
chk "RB2 claude4 idle 5 min ago: own line only" 'has "LOW-BUSY claude4 30%" && ! has fleet && [ "$(grep -c LOW-BUSY <<<"$OUT")" = 1 ]'
rb; wt claude2 $((NOW-1200)) $((NOW-660)) idle; wt claude4 $((NOW-1200)) $((NOW-660)) idle; wt claude2 $((NOW-600)) $((NOW-60)) busy; wt claude4 $((NOW-600)) $((NOW-60)) busy; run show
chk "RB3 both busy only 10 min: fleet line stays" 'has "LOW-BUSY fleet: claude2,claude4 p0-standby 210m"'
rb; wt claude2 $((NOW-1200)) $((NOW-60)) busy; wt claude4 $((NOW-1200)) $((NOW-60)) busy; ALARM_LOWBUSY_RECOVER_MIN=0 run show
chk "RB4 RECOVER_MIN=0: old behaviour, fleet line" 'has "LOW-BUSY fleet: claude2,claude4"'
export ROUTE_WORKER_TICKS=$T/none
reset; rm -f "$STATE_DIR"/*.busy; printf '[{"worker":"claude2","busy":40,"causes":[["p0-standby/in-review",100]]},{"worker":"claude4","busy":30,"causes":[["p0-standby/in-review",110]]}]' >"$T/busy.json"; lbn; run show; NOW=$((T0+11000)); lbn; run show
chk "L15 #1572 in-review fleet line: waits on merges" 'has "LOW-BUSY fleet: claude2,claude4 p0-standby/in-review 210m: P0 work waits on merges" && [ "$(grep -c LOW-BUSY <<<"$OUT")" = 1 ]'
# #3566: LOW-BUSY by the share of tick rows with queued_ok > 0
sh() { python3 -c 'import json,sys
p,n,gap=sys.argv[1:4]; n=int(n); t0=int(sys.argv[4])
with open(p,"w") as f:
    for i in range(n):
        q=0 if gap!="-" and i in [int(x) for x in gap.split(",")] else 3
        f.write(json.dumps({"t":t0+i*60,"w":"claude2","state":"idle","why":"","queued_ok":q})+"\n")' "$ROUTE_WORKER_TICKS" "$@"; }
sb() { export ROUTE_WORKER_TICKS=$T/sticks.jsonl; rm -f "$STATE_DIR"/*.busy; reset; busy 49; lb 7; }
sb; NOW=$((T0+11000)); lb 7; sh 181 90 $((NOW-10800)); run show
chk "S1 one empty row in 181: LOW-BUSY line" 'has "LOW-BUSY claude2 49%"'
sb; NOW=$((T0+11000)); lb 7; sh 181 "$(seq -s, 0 5 180)" $((NOW-10800)); run show
chk "S2 20% rows empty: no LOW-BUSY" '! has LOW-BUSY'
sb; NOW=$((T0+11000)); lb 7; sh 181 90 $((NOW-10800)); ALARM_LOWBUSY_QUEUED_PCT=100 run show
chk "S3 share 100 and one empty row: none" '! has LOW-BUSY'
sb; run show; NOW=$((T0+11000)); lb 7; : >"$ROUTE_WORKER_TICKS"; run show
chk "S4 empty tick log: queued-since stamp decides" 'has "LOW-BUSY claude2 49%"'
sb; run show; NOW=$((T0+11000)); lb 7; sh 20 - $((NOW-1200)); run show
chk "S5 log shorter than the window: stamp decides" 'has "LOW-BUSY claude2 49%"'
chk "S6 usage names the share rule" 'python3 "$S" --help 2>&1 | grep -q ALARM_LOWBUSY_QUEUED_PCT || grep -q "share rule" "$S"'
export ROUTE_WORKER_TICKS=$T/none
: >"$T/busy.json"; rm -f "$STATE_DIR"/*.busy

export ROUTE_WORKERS=claude2
: >"$T/busy.json"; rm -f "$STATE_DIR"/*.busy

# #4537: a slow meter ends inside the total time; a failed run is cached
echo "== total time and failed meter (#4537)"
printf '#!/bin/bash\necho x >>"%s/meter.n"\nsleep 10\n' "$T" >"$T/slow-meter"; chmod +x "$T/slow-meter"
reset; rm -f "$STATE_DIR"/*.busy "$T/meter.n"; hb busy
ST=$(date +%s)
OUT=$(ALARM_NOW=$NOW ALARM_TOTAL_S=5 ALARM_BUSY_CMD="$T/slow-meter" python3 "$S" show 2>&1)
EL=$(( $(date +%s) - ST ))
chk "TT1 slow meter, total 5 s: show ends under 8 s" '[ "$EL" -lt 8 ]'
chk "TT2 one meter run so far" '[ "$(wc -l <"$T/meter.n")" = 1 ]'
NOW=$((NOW+60)); hb busy
ALARM_TOTAL_S=5 ALARM_BUSY_CMD="$T/slow-meter" run show
chk "TT3 second run inside TTL: no new meter run" '[ "$(wc -l <"$T/meter.n")" = 1 ]'
chk "TT4 cache marked stale" 'grep -q "\"stale\": true" "$STATE_DIR"/*.busy'
reset; rm -f "$STATE_DIR"/*.busy; hb busy
ALARM_TOTAL_S=0.1 ALARM_PRS_CMD="sleep 3" run show
chk "TT5 no time left: skipped call is named" 'has "out of time" && has sleep'

finish
