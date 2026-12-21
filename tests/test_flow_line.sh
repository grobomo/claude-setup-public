#!/bin/bash
# Tests for tools/flow-line (#1594): hysteresis per alarm, collectors, actions.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
F=${FLOW_TOOL:-$D/tools/flow-line}
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
export FLOW_FILE=$T/flow.jsonl XDG_STATE_HOME=$T/state
mkdir -p "$T/state"
GOOD='{"t":1,"busy":{"w1":90,"w2":85},"since_merge_min":10,"p95_min":30,"merges_h":12,"merges_h_4h":9,"ci_min_per_merge":10,"batch_ratio":0.9,"startable":5,"free":1,"p0_no_startable_min":0,"error_min_h":0,"open_prs":8,"manager_actions":0,"claims_p95_s":10}'
# row FIELD JSON: the good row with one field replaced
row() { python3 -I -c '
import json, sys
r = json.loads(sys.argv[1]); r[sys.argv[2]] = json.loads(sys.argv[3]); print(json.dumps(r))
' "$GOOD" "$1" "$2"; }
good() { row t 1; }
on() { "$F" alarms | grep -q "ALARM $1"; }

while read -r fld badv name; do
  { good; good; row "$fld" "$badv"; } >"$FLOW_FILE"
  on "$name" && no "$name: one bad row fired" || ok "$name: one bad row alone fires nothing"
  row "$fld" "$badv" >>"$FLOW_FILE"
  on "$name" && ok "$name: fires after 2 bad rows" || no "$name: did not fire after 2"
  { good; good; } >>"$FLOW_FILE"
  on "$name" && ok "$name: still on after 2 good rows" || no "$name: cleared too early"
  good >>"$FLOW_FILE"
  on "$name" && no "$name: not cleared after 3 good rows" || ok "$name: clears after 3 good rows"
done <<'EOL'
busy {"w1":90,"w2":50} busy
since_merge_min 45 since_merge
p95_min 90 p95
merges_h_4h 3 merges_h
ci_min_per_merge 20 ci_min
batch_ratio 0.2 batches
startable 2 startable
p0_no_startable_min 12 p0_none
error_min_h 7 errors
open_prs 40 open_prs
manager_actions 3 manager
claims_p95_s 75 claims_p95
EOL

for v in 40 8 40 8 40; do row open_prs $v; done >"$FLOW_FILE"
on open_prs && no "alternating rows fired" || ok "alternating bad/good rows fire nothing"
{ row open_prs 40; row open_prs null; row open_prs 40; } >"$FLOW_FILE"
on open_prs && ok "null row is skipped, 2 bad still fire" || no "null row broke the streak"
"$F" facts | grep -q "ALARMS open_prs (action merger-run-now)" && ok "facts names alarm and action" || no "facts: $("$F" facts)"
good >"$FLOW_FILE"
"$F" facts | grep -q "no alarms" && ok "facts: no alarms" || no "facts clean: $("$F" facts)"

# collectors: fake gh, fake measure, fake router ticks
N=1800000000
iso() { date -u -d "@$1" +%Y-%m-%dT%H:%M:%SZ; }
cat >"$T/gh" <<EOT
#!/bin/sh
case "\$*" in
*"--state open"*) echo '[{"number":1},{"number":2},{"number":3}]' ;;
*) echo '[{"number":9,"mergedAt":"$(iso $((N-600)))","latestReviews":[{"state":"APPROVED","submittedAt":"$(iso $((N-1800)))"}]},{"number":8,"mergedAt":"$(iso $((N-7200)))","latestReviews":[]}]' ;;
esac
EOT
cat >"$T/measure" <<'EOT'
#!/bin/sh
echo '[{"worker":"w1","host":"local","busy":90},{"worker":"w2","host":"h","unreadable":true}]'
EOT
chmod +x "$T/gh" "$T/measure"
for k in 0 1 2; do
  t=$((N-120+k*60))
  echo "{\"t\":$t,\"w\":\"w1\",\"state\":\"p0-standby\",\"sub\":\"none-startable\",\"queued_ok\":1}"
  echo "{\"t\":$t,\"w\":\"w2\",\"state\":\"busy\",\"queued_ok\":1}"
done >"$T/ticks.jsonl"
: >"$FLOW_FILE"
FLOW_NOW=$N FLOW_GH=$T/gh FLOW_MEASURE=$T/measure ROUTE_WORKER_TICKS=$T/ticks.jsonl "$F" row >/dev/null
r=$(cat "$FLOW_FILE")
chk() { echo "$r" | grep -q "$2" && ok "collect: $1" || no "collect: $1 ($r)"; }
chk "open PRs" '"open_prs": 3'
chk "min since merge" '"since_merge_min": 10'
chk "merges per hour" '"merges_h": 1'
chk "approved->merged p95" '"p95_min": 20'
chk "busy per worker" '"w1": 90'
chk "startable" '"startable": 1'
chk "free" '"free": 1'
chk "P0 no startable" '"p0_no_startable_min": 2'
chk "no source stays null" '"manager_actions": null'

# #1721 batch_ratio and ci_min_per_merge from the measure tools
printf '#!/bin/sh\n[ "$1" = "%s/blog" ] && echo 0.75\n' "$T" >"$T/mbatch"
printf '#!/bin/sh\necho 12.5\n' >"$T/mci"
printf '#!/bin/sh\nexit 3\n' >"$T/mfail"
printf '#!/bin/sh\necho garbage\n' >"$T/mjunk"
chmod +x "$T/mbatch" "$T/mci" "$T/mfail" "$T/mjunk"
mr() { : >"$FLOW_FILE"; FLOW_NOW=$N FLOW_GH=$T/gh FLOW_MEASURE=$T/measure ROUTE_WORKER_TICKS=$T/ticks.jsonl FLOW_BATCH_LOG=$T/blog FLOW_BATCH_CMD=$1 FLOW_CI_CMD=$2 "$F" row >/dev/null && python3 -I -c 'import json,sys; r=json.loads(open(sys.argv[1]).read()); print(r["batch_ratio"], r["ci_min_per_merge"])' "$FLOW_FILE"; }
[ "$(mr "$T/mbatch" "$T/mci")" = "0.75 12.5" ] && ok "measure: batch_ratio and ci_min from the tools" || no "measure: $(mr "$T/mbatch" "$T/mci")"
v=$(mr "$T/mfail" "$T/mjunk")
[ "$v" = "None None" ] && ok "measure: failing tool gives null, no crash" || no "measure fail: $v"
# #1721 a merged PR with no APPROVED review: p95 from createdAt
cat >"$T/ghn" <<EOT
#!/bin/sh
case "\$*" in
*"--state open"*) echo '[]' ;;
*) echo '[{"number":5,"createdAt":"$(iso $((N-3000)))","mergedAt":"$(iso $((N-600)))","latestReviews":[]}]' ;;
esac
EOT
chmod +x "$T/ghn"
: >"$FLOW_FILE"
FLOW_NOW=$N FLOW_GH=$T/ghn FLOW_MEASURE=$T/measure ROUTE_WORKER_TICKS=$T/none "$F" row >/dev/null
grep -q '"p95_min": 40' "$FLOW_FILE" && ok "p95: unreviewed merge counts from createdAt" || no "p95 no review: $(cat "$FLOW_FILE")"

# #1679 lock-held error rows are not error time; a real error is
L=$T/lh.jsonl
{
 echo "{\"t\":$((N-1800)),\"w\":\"w1\",\"state\":\"ok\"}"
 echo "{\"t\":$((N-1200)),\"w\":\"w1\",\"state\":\"error\",\"why\":\"lock-held\"}"
 echo "{\"t\":$((N-600)),\"w\":\"w1\",\"state\":\"ok\"}"
} >"$L"
em() { : >"$FLOW_FILE"; FLOW_NOW=$N FLOW_GH=$T/gh FLOW_MEASURE=$T/measure ROUTE_WORKER_TICKS=$L "$F" row >/dev/null; grep -o '"error_min_h": [0-9.null]*' "$FLOW_FILE"; }
[ "$(em)" = '"error_min_h": 0.0' ] && ok "lock-held row adds 0 error min" || no "lock-held: $(em)"
echo "{\"t\":$((N-300)),\"w\":\"w1\",\"state\":\"error\",\"why\":\"assign\"}" >>"$L"
echo "{\"t\":$((N-240)),\"w\":\"w1\",\"state\":\"ok\"}" >>"$L"
[ "$(em)" = '"error_min_h": 1.0' ] && ok "real error still counts" || no "real error: $(em)"
# stale ticks (router not ticking) give null, not a good value
: >"$FLOW_FILE"
FLOW_NOW=$((N+7200)) FLOW_GH=$T/gh FLOW_MEASURE=$T/measure ROUTE_WORKER_TICKS=$T/ticks.jsonl "$F" row >/dev/null
grep -q '"startable": null' "$FLOW_FILE" && ok "stale ticks: startable null" || no "stale ticks"

# 2 bad rows through `row`: the action runs, the event is logged
mkdir -p "$T/act"
printf '#!/bin/sh\necho "$1" >"%s/ran"\n' "$T" >"$T/act/merger-run-now"; chmod +x "$T/act/merger-run-now"
python3 -c "print('['+','.join('{\"number\":%d}'%i for i in range(40))+']')" >"$T/many"
cat >"$T/gh2" <<EOT
#!/bin/sh
case "\$*" in *"--state open"*) cat $T/many ;; *) echo '[]' ;; esac
EOT
chmod +x "$T/gh2"
: >"$FLOW_FILE"
for i in 1 2; do
  out=$(FLOW_ACTIONS_DIR=$T/act FLOW_NOW=$((N+i)) FLOW_GH=$T/gh2 FLOW_MEASURE=$T/measure ROUTE_WORKER_TICKS=$T/none "$F" row)
  [ "$i" = 1 ] && [ -n "$out" ] && no "first bad row printed an alarm: $out"
done
echo "$out" | grep -q "ALARM open_prs fire.*merger-run-now: started" && ok "fire prints the action it started" || no "fire line: $out"
[ "$(cat "$T/ran" 2>/dev/null)" = open_prs ] && ok "action script ran" || no "action did not run"
grep -q '"event": "fire"' "$T/flow-alarms.jsonl" && ok "event logged" || no "event not logged"
[ "$(wc -l <"$FLOW_FILE")" = 2 ] && ok "one row per call" || no "row count"
out=$(FLOW_NOW=$((N+3)) FLOW_GH=$T/gh2 FLOW_MEASURE=$T/measure ROUTE_WORKER_TICKS=$T/none "$F" row)
[ -z "$out" ] && ok "a third bad row does not fire again" || no "refired: $out"

# #1663: a steady alarm repeats its action every 15 min, not before
rm -f "$T/ran"
rp() { FLOW_ACTIONS_DIR=$T/act FLOW_NOW=$1 FLOW_GH=$T/gh2 FLOW_MEASURE=$T/measure ROUTE_WORKER_TICKS=$T/none "$F" row; }
: >"$FLOW_FILE"; rm -f "$T/flow-alarms.jsonl"
rp $((N+1)) >/dev/null; rp $((N+2)) >/dev/null
out=$(rp $((N+600)))
[ -z "$out" ] && ok "repeat: not after 10 min" || no "early repeat: $out"
out=$(rp $((N+2+900)))
echo "$out" | grep -q "ALARM open_prs repeat.*started" && ok "repeat: after 15 min" || no "no repeat: $out"
out=$(rp $((N+2+960)))
[ -z "$out" ] && ok "repeat: timer restarts" || no "double repeat: $out"
# not installed -> runs on the next row once installed
: >"$FLOW_FILE"; rm -f "$T/flow-alarms.jsonl" "$T/ran"
mkdir -p "$T/empty"
for i in 1 2; do FLOW_ACTIONS_DIR=$T/empty FLOW_NOW=$((N+i)) FLOW_GH=$T/gh2 FLOW_MEASURE=$T/measure ROUTE_WORKER_TICKS=$T/none "$F" row >/dev/null; done
grep -q "not installed" "$T/flow-alarms.jsonl" || no "setup: not installed not logged"
out=$(rp $((N+3)))
echo "$out" | grep -q "open_prs repeat.*started" && [ -f "$T/ran" ] && ok "repeat: not installed runs once installed" || no "not-installed retry: $out"
# still missing -> no repeat on later rows
rm -f "$T/ran"; rm -f "$T/flow-alarms.jsonl"; : >"$FLOW_FILE"
for i in 1 2 3 4 5; do out=$(FLOW_ACTIONS_DIR=$T/empty FLOW_NOW=$((N+i)) FLOW_GH=$T/gh2 FLOW_MEASURE=$T/measure ROUTE_WORKER_TICKS=$T/none "$F" row); [ "$i" -ge 3 ] && [ -n "$out" ] && no "missing action repeated at +$i: $out"; done
grep -q '"event": "repeat"' "$T/flow-alarms.jsonl" && no "missing repeat logged" || ok "repeat: action still missing -> no repeat"

# #1598 tick: the PR part (gh) only every 15 min; workers part every time
printf '#!/bin/sh\necho x >>"%s/ghcalls"\nexec "%s/gh" "$@"\n' "$T" "$T" >"$T/ghc"; chmod +x "$T/ghc"
: >"$FLOW_FILE"; rm -f "$T/ghcalls"
tk() { FLOW_NOW=$1 FLOW_GH=$T/ghc FLOW_MEASURE=$T/measure ROUTE_WORKER_TICKS=$T/ticks.jsonl "$F" tick >/dev/null; }
tk $N; n1=$(wc -l <"$T/ghcalls")
tk $((N+300)); tk $((N+600)); n2=$(wc -l <"$T/ghcalls")
[ "$n1" -gt 0 ] && [ "$n2" = "$n1" ] && ok "tick: 5 and 10 min later gh is not asked again" || no "tick gh calls $n1 $n2"
tk $((N+900)); n3=$(wc -l <"$T/ghcalls")
[ "$n3" -gt "$n2" ] && ok "tick: 15 min later gh is asked again" || no "tick: no PR refresh"
[ "$(wc -l <"$FLOW_FILE")" = 4 ] && [ "$(sed -n 2p "$FLOW_FILE" | grep -c '"open_prs": 3')" = 1 ] && ok "tick: a row each time, PR part carried over" || no "tick rows"
# #1654: the shipped actions (fake systemctl / systemd-run, no units)
A=$D/modules/claude/continuous-work/flow-actions
for n in card-writer-tick card-writer-p0 merger-run-now shrink-batch error-tick-report manager-action-card; do
  [ -x "$A/$n" ] || no "action $n not shipped"
done
cat >"$T/sc" <<EOT
#!/bin/sh
echo "sc \$*" >>$T/calls
case "\$*" in *is-active*) [ -f $T/busy ] ;; esac
EOT
printf '#!/bin/sh\necho "sr $*" >>%s/calls\n' "$T" >"$T/sr"
printf '#!/bin/sh\necho "w1 error/assign 7"\n' >"$T/mb"
chmod +x "$T/sc" "$T/sr" "$T/mb"
echo ROUTE_ENABLED=1 >"$T/wenv"
export FLOW_ACTION_SYSTEMCTL=$T/sc FLOW_ACTION_SYSTEMD_RUN=$T/sr FLOW_ACTION_BUSY=$T/mb FLOW_ACTION_ENV=$T/wenv
L=$T/state/claude-setup/flow-actions.log
: >"$FLOW_FILE"; rm -f "$T/calls"
for i in 1 2; do
  out=$(FLOW_ACTIONS_DIR=$A FLOW_NOW=$((N+i)) FLOW_GH=$T/gh2 FLOW_MEASURE=$T/measure ROUTE_WORKER_TICKS=$T/none "$F" row)
done
echo "$out" | grep -q "merger-run-now: started" && ok "shipped dir: fire event says started" || no "shipped fire: $out"
grep -q "start --no-block claude-merge-sweep.service" "$T/calls" && ok "merger-run-now starts the sweep unit" || no "no sweep start"
grep -q "merger-run-now (open_prs): started" "$L" && ok "action logs one line" || no "log: $(cat "$L")"
touch "$T/busy"; : >"$T/calls"
"$A/merger-run-now" x >/dev/null; r=$?
[ $r = 0 ] && ! grep -q start "$T/calls" && ok "merger-run-now: no-op when the sweep runs" || no "busy sweep restarted"
"$A/card-writer-tick" x >/dev/null
tail -1 "$L" | grep -q "already runs" && ! grep -q "^sr" "$T/calls" && ok "card writer: no-op when its pass runs" || no "busy writer"
rm -f "$T/busy"
"$A/card-writer-p0" x >/dev/null
grep -q "^sr --user --no-block --collect --unit=flow-card-writer .*tools/route-cards-to-workers$" "$T/calls" && ok "card writer: one router pass in its own unit" || no "writer: $(cat "$T/calls")"
: >"$T/calls"; : >"$T/wenv"
"$A/card-writer-tick" x >/dev/null
! grep -q "^sr" "$T/calls" && tail -1 "$L" | grep -q "ROUTE_ENABLED" && ok "card writer: off when routing is off" || no "writer ran with routing off"
"$A/error-tick-report" x >/dev/null
tail -1 "$L" | grep -q "error/assign" && ok "error-tick-report logs the error causes" || no "err: $(tail -1 "$L")"
for n in shrink-batch manager-action-card; do
  "$A/$n" x >/dev/null && tail -1 "$L" | grep -q "no-op: .*no source" && ok "$n: logged no-op with reason" || no "$n"
done
# claim-check numbers (#1700): fixture rows in a temp state dir
C=$T/claims; mkdir -p "$C"; CN=1800000000
cl() { FLOW_FILE=$C/flow.jsonl FLOW_NOW=$CN FLOW_GH=$T/gh2 FLOW_MEASURE=$T/measure ROUTE_WORKER_TICKS=$T/none "$F" row; }
cf() { tail -1 "$C/flow.jsonl" | python3 -I -c 'import json,sys; r=json.load(sys.stdin); print(r["claims_checks"], r["claims_refused"], r["claims_p95_s"], r["claims_breakglass"])'; }
cl >/dev/null; rc=$?
[ "$rc" = 0 ] && [ "$(cf)" = "0 0 None 0" ] && ok "claims: no file gives zeros, exit 0" || no "claims missing: rc=$rc $(cf)"
{ for s in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 75; do
    echo "{\"t\":$((CN-60)),\"refused\":$([ "$s" -le 3 ] && echo true || echo false),\"seconds\":$s}"; done
  echo "{\"t\":$((CN-4*3600)),\"refused\":true,\"seconds\":999}"; echo 'not json'; } >"$C/flow-claims.jsonl"
old=$(date -u -d @$((CN-5*3600)) +%Y-%m-%dT%H:%M:%SZ); new=$(date -u -d @$((CN-600)) +%Y-%m-%dT%H:%M:%SZ)
printf '%s break-glass used: claim_gate | reason: x\n' "$old" "$new" "$new" >"$C/break-glass.log"
cl >/dev/null
[ "$(cf)" = "20 3 75 2" ] && ok "claims: counts, p95 and break-glass in the 3 h window" || no "claims counts: $(cf)"
out=$(cl)
echo "$out" | grep -q "ALARM claims_p95 fire" && ok "claims: p95 75 s flagged as a breach" || no "claims p95 alarm: $out"
FLOW_FILE=$C/flow.jsonl "$F" facts | grep -q "claims 20/refused 3 p95 75s break-glass 2" && ok "claims: in the facts line" || no "claims facts: $(FLOW_FILE=$C/flow.jsonl "$F" facts)"

# #1725 merges_h_4h: hourly merges 1,15,9,9 (newest first) -> 4 h avg 8.5
mg=""; h=0
for c in 1 15 9 9; do
  for i in $(seq "$c"); do mg="$mg{\"number\":$i,\"mergedAt\":\"$(iso $((N-h*3600-60*i)))\"},"; done
  h=$((h+1))
done
printf '#!/bin/sh\ncase "$*" in *"--state open"*) echo "[]";; *) cat %s/mg.json;; esac\n' "$T" >"$T/gh4"
echo "[${mg%,}]" >"$T/mg.json"; chmod +x "$T/gh4"
: >"$FLOW_FILE"
FLOW_NOW=$N FLOW_GH=$T/gh4 FLOW_MEASURE=$T/measure ROUTE_WORKER_TICKS=$T/ticks.jsonl "$F" row >/dev/null
r=$(cat "$FLOW_FILE")
chk "4h fixture: last hour 1" '"merges_h": 1,'
chk "4h fixture: 4 h average 8.5" '"merges_h_4h": 8.5'
"$F" facts | grep -q "(4h 8.5)" && ok "facts shows the 4 h average" || no "facts 4h: $("$F" facts)"
{ row merges_h 1; row merges_h 1; } >"$FLOW_FILE"
on merges_h && no "merges_h 1 with 4h avg 9 fired" || ok "single bad hour, good 4 h avg: no alarm"
exit $fail
