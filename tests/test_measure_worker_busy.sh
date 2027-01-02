#!/bin/sh
# Tests for tools/measure-worker-busy (#1399). Fake roster, fake ssh.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
M=${MEASURE_TOOL:-$D/tools/measure-worker-busy}
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
N=1800000000   # "now"; window 10 h = 36000 s
B=$((N-36000))
export MEASURE_NOW=$N ROUTE_ROSTER=$T/roster ROUTE_SSH=$T/fakessh
export XDG_STATE_HOME=$T/state
mkdir -p "$T/state/claude-setup"
iso() { date -u -d "@$1" +%Y-%m-%dT%H:%M:%S+0000; }
# local lc: 0-1h run a, 0.5-1.5h run b (overlap) = 1.5 h busy;
# run c starts 9 h in and never ends = 1 h open at the end
L=$T/state/claude-setup/as-lc.log
{
printf '%s\troute-1\tstart\tx\n' "$(iso $B)"
printf '%s\troute-2\tstart\tx\n' "$(iso $((B+1800)))"
printf '%s\troute-1\tend\trc=0\n' "$(iso $((B+3600)))"
printf '%s\troute-2\tend\trc=0\n' "$(iso $((B+5400)))"
printf '%s\troute-3\tstart\tx\n' "$(iso $((B+32400)))"
} >"$L"
printf 'local lc 1\nh1.example r1 1\nh2.example r2 1\n' >"$T/roster"
cat >"$T/fakessh" <<EOF
#!/bin/sh
case "\$*" in
*h1.example*) echo '{"user":"r1","runs":[[$((B+3600)),7,"start",null],[$((B+7200)),7,"end",0]]}' ;;
*) exit 255 ;;
esac
EOF
chmod +x "$T/fakessh"
out=$(python3 -I "$M" --hours 10 2>&1); rc=$?
echo "$out"
[ $rc = 0 ] && echo "$out" | grep -q '^lc  *25% p0  *0% gap 450m n=3' \
  && ok "local: overlap merged, open run counted" || no "local"
echo "$out" | grep -q '^r1  *10% p0  *0% gap 480m n=1' \
  && ok "remote worker" || no "remote"
# P0-busy (#4453): P0 card 1, card 2 labelled p0-of-1, card 3 not: 1.5 of 10 h
printf '{"card":1,"when":1}' >"$T/P0"
printf '#!/bin/bash\n[ "$1" = 2 ] && echo p0-of-1 || echo worker-ok\n' >"$T/labels"; chmod +x "$T/labels"
pout=$(STATE_DIR=$T MEASURE_LABELS_CMD="$T/labels" python3 -I "$M" --hours 10 2>&1)
echo "$pout" | grep -q '^lc  *25% p0  *15% ' && ok "P0-busy counts only P0 cards" || no "p0busy: $pout"
# #4508: MEASURE_LABELS_CMD unset: labels come from the board's cards copy
printf '{"v":2,"status":[],"items":[{"number":2,"labels":["p0-of-1"]},{"number":3,"labels":["worker-ok"]}]}' >"$T/cards.json"
pout=$(STATE_DIR=$T BOARD_CARDS_CACHE=$T/cards.json BOARD_CONFIG=/nonexistent python3 -I "$M" --hours 10 2>&1)
echo "$pout" | grep -q '^lc  *25% p0  *15% ' && ok "default lookup: copy gives p0 > 0" || no "copy p0: $pout"
pout=$(STATE_DIR=$T BOARD_CARDS_CACHE=$T/none.json BOARD_CONFIG=/nonexistent python3 -I "$M" --hours 10 2>&1)
echo "$pout" | grep -q '^lc  *25% p0 *? gap' && ok "no copy: p0 ?" || no "no copy: $pout"
[ -z "$(echo "$pout" | awk 'length>38')" ] && ok "p0 ? within 38 columns" || no "p0 ? width"
STATE_DIR=$T BOARD_CARDS_CACHE=$T/none.json BOARD_CONFIG=/nonexistent python3 -I "$M" --hours 10 --json \
  | python3 -I -c 'import json,sys; d=json.load(sys.stdin); assert d[0]["p0busy"] is None and d[0]["busy"]==25' \
  && ok "--json p0busy null" || no "json null"
# the readers of --json take null: no P0 line, no crash
echo '[{"worker":"lc","busy":25,"p0busy":null}]' >"$T/null.json"
fo=$(python3 -I "$D/modules/claude/continuous-work/fleet-busy-fact.py" "$T/null.json" 2>&1)
echo "$fo" | grep -q 'Fleet busy 3h' && ! echo "$fo" | grep -q 'P0 busy' \
  && ok "fleet-busy-fact reads p0 null" || no "fleet-busy-fact null: $fo"
rm -f "$T/P0"
echo "$out" | grep -q '^h2.example: unreadable$' && ! echo "$out" | grep -q 'r2 .*%' \
  && ok "unreadable host, not 0%" || no "unreadable"
[ -z "$(echo "$out" | awk 'length>38')" ] && ok "38 columns" || no "width"
rm "$L"
out=$(python3 -I "$M" --hours 10 2>&1)
echo "$out" | grep -q '^lc: unreadable$' && ok "missing local log" || no "missing log"
j=$(python3 -I "$M" --hours 10 --json); echo "$j" | python3 -I -c 'import json,sys; d=json.load(sys.stdin); assert len(d)==3 and d[2]["unreadable"]' \
  && ok "--json" || no "json"
python3 -I "$M" --hours 0 >/dev/null 2>&1; [ $? = 2 ] && ok "bad hours" || no "bad hours"
# new host: no code change
printf 'h1.example r1 1\nh1.example r3 1\n' >"$T/roster"
out=$(python3 -I "$M" --hours 10 2>&1)
echo "$out" | grep -q '^r3: unreadable' && ok "added worker shows up" || no "added"
# item 6: du / rules-sync lines are not runs; a crash-open run ends at
# the next run start
{
printf '%s\troute-1\tstart\tx\n' "$(iso $B)"
printf '%s\tdu\tstart\tx\n' "$(iso $((B+10000)))"
printf '%s\tdu\tend\trc=0\n' "$(iso $((B+20000)))"
printf '%s\trules-sync\tstart\tx\n' "$(iso $((B+21000)))"
printf '%s\tfix\tstart\tx\n' "$(iso $((B+3600)))"
printf '%s\tfix\tend\trc=0\n' "$(iso $((B+7200)))"
} >"$L"
printf 'local lc 1\n' >"$T/roster"
j=$(python3 -I "$M" --hours 10 --json)
echo "$j" | python3 -I -c 'import json,sys; d=json.load(sys.stdin)[0]; print(d); assert d["busy"]==20 and d["runs"]==2' \
  && ok "du not busy; crash-open ends at next start" || no "du/crash"
# item 7/8: causes add up to the idle minutes
K=$T/ticks; export ROUTE_WORKER_TICKS=$K
{
printf '{"t":%s,"w":"lc","state":"no-cards","why":"A","queued_ok":0}\n' $((B+7200))
printf '{"t":%s,"w":"lc","state":"cap","why":"","queued_ok":2}\n' $((B+7200+600))
printf '{"t":%s,"w":"zz","state":"stopped","why":"","queued_ok":0}\n' $((B+7200))
} >"$K"
j=$(python3 -I "$M" --hours 10 --json --causes)
echo "$j" | python3 -I -c '
import json,sys
d=json.load(sys.stdin)[0]; c=d["causes"]; print(c)
assert c["no-cards/A"]==10 and c["cap"]==15 and "stopped" not in c
assert sum(c.values())==480, sum(c.values())' \
  && ok "causes sum to idle minutes (8 h)" || no "causes"
python3 -I "$M" --hours 10 --causes | grep -q '^  no-cards/A  *10m$' \
  && ok "--causes text" || no "causes text"
python3 -I "$M" --hours 10 --causes | awk 'length>38' | grep -q . && no "causes width" || ok "causes 38 columns"
# #1538: H (open PR) dominating p0-standby -> merge-backlog label
H=$T/ticksh
{
printf '{"t":%s,"w":"lc","state":"p0-standby","why":{"B":58,"C":17,"D":2,"H":48,"G":20}}\n' $((B+7200))
printf '{"t":%s,"w":"lc","state":"no-cards","why":"G:30,H:5"}\n' $((B+7200+600))
printf '{"t":%s,"w":"lc","state":"p0-standby","why":"H,G"}\n' $((B+7200+1200))
} >"$H"
o=$(ROUTE_WORKER_TICKS=$H python3 -I "$M" --hours 10 --causes)
echo "$o"
echo "$o" | grep -q 'merge-backlog/p0-standby  *10m$' && ok "H dominates: merge-backlog" || no "H label"
echo "$o" | grep -q 'no-cards/G,H  *10m$' && ok "G dominates: label kept" || no "G label"
echo "$o" | grep -q 'p0-standby/H,G  ' && ok "no counts: label kept" || no "plain label"
# #1572: the router's sub splits p0-standby into two causes, old total kept
H2=$T/ticks2
{
printf '{"t":%s,"w":"lc","state":"p0-standby","why":"H:5","sub":"in-review"}\n' $((B+7200))
printf '{"t":%s,"w":"lc","state":"p0-standby","why":"G:5","sub":"none-startable"}\n' $((B+7200+600))
printf '{"t":%s,"w":"lc","state":"no-cards","why":"A"}\n' $((B+7200+1200))
} >"$H2"
o=$(ROUTE_WORKER_TICKS=$H2 python3 -I "$M" --hours 10 --causes)
echo "$o"
echo "$o" | grep -q 'p0-standby/in-review  *10m$' && ok "in-review cause" || no "in-review"
echo "$o" | grep -q 'p0-standby/none-startable  *10m$' && ok "none-startable cause" || no "none-startable"
echo "$o" | grep -q 'p0-standby (all)  *20m$' && ok "old total kept" || no "total"
# #1966: a lock-held row takes no idle time
H3=$T/ticks3
{
printf '{"t":%s,"w":"lc","state":"p0-standby","why":"G:5","sub":"none-startable"}\n' $((B+7200))
printf '{"t":%s,"w":"lc","state":"error","why":"lock-held"}\n' $((B+7200+300))
printf '{"t":%s,"w":"lc","state":"p0-standby","why":"G:5","sub":"none-startable"}\n' $((B+7200+600))
printf '{"t":%s,"w":"lc","state":"no-cards","why":"A"}\n' $((B+7200+1200))
} >"$H3"
o=$(ROUTE_WORKER_TICKS=$H3 python3 -I "$M" --hours 10 --causes)
echo "$o"
echo "$o" | grep -q 'lock-held' && no "lock-held row kept" || ok "lock-held row skipped"
echo "$o" | grep -q 'p0-standby/none-startable  *20m$' && ok "lock-held time to p0-standby" || no "p0-standby 20m"
printf '{"t":%s,"w":"lc","state":"error","why":"lock-held"}\n' $((B+7200)) >"$T/ticks4"
o=$(ROUTE_WORKER_TICKS=$T/ticks4 python3 -I "$M" --hours 10 --causes)
echo "$o"
echo "$o" | grep -q 'lock-held' && no "only lock-held: row kept" || ok "only lock-held: not a cause"
echo "$o" | grep -q '^  no-data ' && ok "only lock-held: no-data" || no "no-data"
# #5379: the waker's tick-killed row shows as "router killed", not no-data
printf '{"t":%s,"w":"lc","state":"error","why":"tick-killed"}\n' $((B+7200)) >"$T/ticks5"
o=$(ROUTE_WORKER_TICKS=$T/ticks5 python3 -I "$M" --hours 10 --causes)
echo "$o"
echo "$o" | grep -q 'router killed' && ok "tick-killed row: router killed" || no "router killed"
# #4536: 5000 events over 300 cards, gh sleeps 1 s per call: the meter
# makes one batched call, so it ends well inside 20 s
P=$T/perf; mkdir -p "$P"
printf '{"card":1,"when":1}' >"$P/P0"
printf 'REPO=o/r\n' >"$P/board.env"
printf '#!/bin/sh\nsleep 1\necho 2\necho 3\n' >"$P/gh"; chmod +x "$P/gh"
python3 -I -c '
import sys, time
n=int(sys.argv[2]); b=int(sys.argv[3]); out=[]
f=lambda t: time.strftime("%Y-%m-%dT%H:%M:%S+0000", time.gmtime(t))
for k in range(n//2):
    c=k%300+10; t=b+k*6
    out.append("%s\troute-%d\tstart\tx" % (f(t), c))
    out.append("%s\troute-%d\tend\trc=0" % (f(t+3), c))
open(sys.argv[1],"w").write("\n".join(out)+"\n")' "$L" 5000 $((B+100))
printf 'local lc 1\n' >"$T/roster"
pout=$(STATE_DIR=$P GH=$P/gh BOARD_CONFIG=$P/board.env BOARD_CARDS_CACHE=$P/none.json timeout 20 python3 -I "$M" --hours 10 2>&1)
echo "$pout" | grep -q '^lc  *.*p0  *[0-9]*% ' && ok "5000 events, slow gh: under 20 s" || no "perf: $pout"
exit $fail
