# shellcheck shell=bash
# #4927: a Queued card whose text names a P0 PR that waits over 4 h is boosted to P1.
# Sourced by test_route_cards_to_workers.sh (uses its reset, cards, card, r, chk, W).
cat >"$T/bin/readcard" <<'XEOF'
#!/bin/bash
[ "$1" = 6 ] && echo "Done when: PRs 4022 and 4073 are unblocked" || echo "plain card"
XEOF
chmod +x "$T/bin/readcard"; export ROUTE_CARDBODY_CMD=$T/bin/readcard
oldpr=$(( $(date +%s) - 6*3600 )); newpr=$(( $(date +%s) - 3600 ))
mkpr() { printf '[{"number":4073,"title":"#20 x","files":[],"headRefName":"claude3/20-x","created":%s}]' "$1"; }
export ROUTE_PR_FILES_CMD="cat $T/prfiles.json"
reset; cards "$(card 20 Now 0 "$W")" "$(card 5 Queued 2 "$W")" "$(card 6 Queued 3 "$W")"
mkpr "$oldpr" >"$T/prfiles.json"; r
chk "BP1 card naming a P0 PR waiting 6 h outranks a prio-2 card" '[[ $OUT == *"claude2: gets #6"* && $OUT == *"#6 boosted to P1"* ]]'
reset; cards "$(card 20 Now 0 "$W")" "$(card 5 Queued 2 "$W")" "$(card 6 Queued 3 "$W")"
mkpr "$newpr" >"$T/prfiles.json"; r
chk "BP2 the PR waits only 1 h: no boost" '[[ $OUT == *"claude2: gets #5"* && $OUT != *boosted* ]]'
reset; cards "$(card 20 Now 3 "$W")" "$(card 5 Queued 2 "$W")" "$(card 6 Queued 3 "$W")"
mkpr "$oldpr" >"$T/prfiles.json"; r
chk "BP3 the PR is not a P0 card's: no boost" '[[ $OUT == *"claude2: gets #5"* ]]'
# #5253: 400 Queued cards (cards-json shape: updated, iu), a stuck P0 PR,
# each read-card 50 ms and counted. Cold tick: at most 20 reads; warm
# cache: 0 reads; tick time under 10x the no-stuck-PR baseline.
cat >"$T/bin/readcard" <<XEOF
#!/bin/bash
echo "\$1" >>"$T/reads"; sleep 0.05
[ "\$1" = 106 ] && echo "needs PR 4073" || echo "plain card"
XEOF
big() { local n a=("$(card 20 Now 0 "$W")"); for n in $(seq 101 500); do
  a+=("{\"number\":$n,\"status\":\"Queued\",\"prio\":3,\"pin\":false,\"state\":\"OPEN\",\"labels\":[$W],\"updated\":\"u$n\",\"iu\":\"i$n\"}")
  done; cards "${a[@]}"; }
# shellcheck disable=SC2034 # NR, TMS read in chk eval strings
tick() { rm -f "$T/reads" "$T/routes.db"; : >"$T/reads"; local t0; t0=$(date +%s%N); r
  TMS=$(( ($(date +%s%N) - t0) / 1000000 )); NR=$(wc -l <"$T/reads"); }
reset; rm -f "$STATE_DIR/blocker-texts.json"; big; mkpr "$newpr" >"$T/prfiles.json"; tick; BASE=$TMS
chk "BP4 no stuck PR: 0 card reads" '[ "$NR" = 0 ]'
mkpr "$oldpr" >"$T/prfiles.json"; tick
chk "BP5 400 cards, stuck PR, cold: at most 20 reads" '[ "$NR" -le 20 ] && [[ $OUT == *"boost: 20 card reads, 380 left"* ]]'
chk "BP6 cold tick under 10x baseline ($TMS ms vs $BASE ms)" '[ "$TMS" -lt $(( BASE * 10 )) ]'
python3 -I -c 'import json,sys
json.dump({str(n): ["u%d|i%d" % (n, n), [4073] if n == 106 else []] for n in range(101, 501)}, open(sys.argv[1], "w"))' "$STATE_DIR/blocker-texts.json"
tick
chk "BP7 warm cache: 0 reads, #106 boosted" '[ "$NR" = 0 ] && [[ $OUT == *"#106 boosted to P1"* ]]'
chk "BP8 warm tick under 10x baseline ($TMS ms vs $BASE ms)" '[ "$TMS" -lt $(( BASE * 10 )) ]'
rm -f "$STATE_DIR/blocker-texts.json"
# #5253: a tick over ROUTE_SLOW_TICK_S raises one pain; a killed tick
# (--tick-killed) refreshes the heartbeat and raises it too.
printf '#!/bin/bash\necho "$*" >>"%s/pain.log"\n' "$T" >"$T/bin/pain"; chmod +x "$T/bin/pain"
export PAIN_CMD=$T/bin/pain; rm -f "$T/pain.log"
reset; cards "$(card 5 Queued 2 "$W")"; ROUTE_SLOW_TICK_S=0 r
chk "BP9 tick over the limit: one slow-tick pain" '[ "$(grep -c router-slow-tick "$T/pain.log")" = 1 ] && [[ $OUT == *"slow tick: done"* ]]'
rm -f "$T/pain.log"; reset; cards "$(card 5 Queued 2 "$W")"; r
chk "BP10 fast tick: no pain" '[ ! -s "$T/pain.log" ]'
HB=$STATE_DIR/router-heartbeat.json
echo '{"time": 1, "workers": {"claude2": {"state": "busy"}}, "errors": []}' >"$HB"
r --tick-killed 124 960
chk "BP11 killed tick: fresh heartbeat, verdict kept, error named" 'python3 -I -c "import json,sys,time
h=json.load(open(sys.argv[1])); sys.exit(not (time.time()-h[\"time\"]<60 and h[\"workers\"][\"claude2\"][\"state\"]==\"busy\" and h[\"errors\"]==[\"tick: killed after 960 s (rc 124)\"]))" "$HB"'
chk "BP12 killed tick: one pain, rc 0" '[ "$RC" = 0 ] && grep -q "killed (rc 124)" "$T/pain.log"'
rm -f "$HB"; r --tick-killed 124 960
chk "BP13 killed tick, no heartbeat yet: one is written" '[ -s "$HB" ] && [ "$RC" = 0 ]'
# #5379: a wake tick waits for a lock holder (ROUTE_TICK_LOCK_WAIT); lock exits
# and kills in a row (3) give one manager item that names the holder; a finished
# tick resets the count.
holdlock() { python3 -I -c 'import fcntl,sys,time
f=open(sys.argv[1],"a+"); fcntl.flock(f,fcntl.LOCK_EX); f.seek(0); f.truncate(); f.write("route-now pid 1 since 00:00:00 UTC\n"); f.flush(); time.sleep(float(sys.argv[2]))' "$T/routes.db.lock" "$1" & HP=$!; sleep 0.5; }
reset; cards "$(card 5 Queued 2 "$W")"; holdlock 3
ROUTE_TICK_LOCK_WAIT=20 r; wait "$HP"
chk "BP14 wake tick waits for the holder, then routes" '[[ $OUT != *"another route run"* && $OUT == *"claude2: gets #5"* ]]'
reset; cards "$(card 5 Queued 2 "$W")"; holdlock 3; r; wait "$HP"
chk "BP15 no wait set: exits on a held lock (old behaviour)" '[[ $OUT == *"another route run is active"* ]]'
OLDSEC=$ROUTE_SECRETARY_CMD; export ROUTE_SECRETARY_CMD=$T/bin/secretary5
cat >"$T/bin/secretary5" <<XEOF
#!/bin/bash
echo "\$*" >>"$T/sec.log"
XEOF
chmod +x "$T/bin/secretary5"; rm -f "$T/sec.log" "$STATE_DIR/router-streak.json" "$T/routes.db.lock"
holdlock 12
r; r; chk "BP16 2 lock exits: no manager item yet" '[ ! -s "$T/sec.log" ]'
r
chk "BP17 3rd lock exit in a row: one manager item naming the holder" '[ "$(grep -c "add-local alert" "$T/sec.log")" = 1 ] && grep -q "holder: route-now pid 1" "$T/sec.log"'
r; wait "$HP"
chk "BP18 4th exit in the same streak: still one item" '[ "$(grep -c "add-local alert" "$T/sec.log")" = 1 ]'
reset; cards "$(card 5 Queued 2 "$W")"; r
chk "BP19 a finished tick resets the streak" '[ ! -e "$STATE_DIR/router-streak.json" ]'
rm -f "$T/sec.log"; r --tick-killed 124 960; r --tick-killed 124 960
chk "BP20 2 kills: no manager item" '[ ! -s "$T/sec.log" ]'
r --tick-killed 124 960
chk "BP21 3 kills in a row: one manager item" '[ "$(grep -c "killed by the timeout" "$T/sec.log")" = 1 ]'
rm -f "$STATE_DIR/router-streak.json" "$T/sec.log" "$T/routes.db.lock"; export ROUTE_SECRETARY_CMD=$OLDSEC
unset PAIN_CMD; rm -f "$HB" "$T/pain.log"
export ROUTE_PR_FILES_CMD="echo []"
