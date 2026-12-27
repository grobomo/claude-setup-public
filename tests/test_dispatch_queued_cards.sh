#!/bin/bash
# Tests for tools/dispatch-queued-cards (fake board, gh, dispatch).
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
S="$D/tools/dispatch-queued-cards"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
check() {
  if eval "$2"; then pass=$((pass+1)); echo "PASS  $1"
  else fail=$((fail+1)); echo "FAIL  $1"; echo "      out: $out"; fi
}
cat > "$T/gh" <<EOF
#!/bin/sh
[ -e "$T/gh.fail" ] && exit 1
cat "$T/issues.json"
EOF
# Fake dispatch: logs the card, exits with rc from $T/rc.N or 1.
cat > "$T/disp" <<EOF
#!/bin/sh
echo "\$*" >> "$T/disp.log"
n=\$(echo "\$2" | tr -d '#')
if [ -e "$T/rc.\$n" ]; then exit "\$(cat "$T/rc.\$n")"; fi
exit 1
EOF
# Fake board adopt (#708): logs N and puts it on the fake board
# (Queued), like the real one; exits 1 if $T/adopt.fail exists.
cat > "$T/adopt" <<EOF
#!/bin/sh
[ -e "$T/adopt.fail" ] && { echo boom >&2; exit 1; }
echo "\$1" >> "$T/adopt.log"
python3 -I -c 'import json,sys
p=sys.argv[1]; c=json.load(open(p))
c.append({"number":int(sys.argv[2]),"status":"Queued","prio":3,
 "pin":False,"state":"OPEN","labels":["worker-ok"]})
json.dump(c,open(p,"w"))' "$T/cards.json" "\$1"
EOF
chmod +x "$T/gh" "$T/disp" "$T/adopt"
export GH_BIN="$T/gh" REPO=o/r STATE_DIR="$T/st"
export CARDS_CMD="cat $T/cards.json" DISPATCH_CMD="$T/disp dispatch"
export ADOPT_CMD="$T/adopt"
unset L1_DISPATCH DISPATCH_PER_RUN
run() { rm -f "$T/disp.log"; out=$(python3 -I "$S" "$@" 2>&1); rc=$?; }
sent() { tr '\n' ' ' < "$T/disp.log" 2>/dev/null; }
# cards (#1499: L2 gets manager-held cards only): 5 Queued P2;
# 6 Queued P1; 7 Review; 8 Now; 9 Queued closed; 10 Queued P2 pinned
# (all manager); 11 Queued no label; 12 Queued manager+blocked
cat > "$T/cards.json" <<'EOF'
[{"number":5,"status":"Queued","prio":2,"pin":false,"state":"OPEN","labels":["manager"]},
 {"number":6,"status":"Queued","prio":1,"pin":false,"state":"OPEN","labels":["ui","manager"]},
 {"number":7,"status":"Review","prio":1,"pin":false,"state":"OPEN","labels":["worker-ok"]},
 {"number":8,"status":"Now","prio":1,"pin":false,"state":"OPEN","labels":[]},
 {"number":9,"status":"Queued","prio":1,"pin":false,"state":"CLOSED","labels":["manager"]},
 {"number":10,"status":"Queued","prio":2,"pin":true,"state":"OPEN","labels":["manager"]},
 {"number":11,"status":"Queued","prio":1,"pin":false,"state":"OPEN","labels":[]},
 {"number":12,"status":"Queued","prio":1,"pin":false,"state":"OPEN","labels":["manager","blocked"]}]
EOF
cat > "$T/issues.json" <<'EOF'
[{"number":5,"title":"A","body":"a","labels":["manager"]},
 {"number":6,"title":"B","body":"b","labels":["manager"]},
 {"number":7,"title":"C","body":"c"},{"number":8,"title":"D","body":"d"},
 {"number":9,"title":"F","body":"f","labels":["manager"]},
 {"number":10,"title":"E","body":"e","labels":["manager"]},
 {"number":11,"title":"K","body":"k"},
 {"number":12,"title":"L","body":"l","labels":["manager","blocked"]}]
EOF

run --dry-run
check "Q1 dry run: lists top 2, sends nothing" '[ $rc = 0 ] && echo "$out" | grep -q "#6 B" && echo "$out" | grep -q "#10 E" && [ ! -e "$T/disp.log" ] && [ ! -d "$T/st/dispatch" ]'
run
check "Q2 board order, 2 per run" '[ "$(sent)" = "dispatch #6 dispatch #10 " ]'
check "Q3 markers for no answers" '[ -s "$T/st/dispatch/6" ] && [ -s "$T/st/dispatch/10" ]'
run
check "Q4 next run: next card, marked ones skipped" '[ "$(sent)" = "dispatch #5 " ]'
run
check "Q5 all marked: nothing sent" '[ ! -e "$T/disp.log" ]'
sed -i 's/"body":"b"/"body":"b changed"/' "$T/issues.json"; run
check "Q6 body change asks again" '[ "$(sent)" = "dispatch #6 " ]'
sed -i 's/"title":"E"/"title":"E2"/' "$T/issues.json"; run
check "Q7 title change asks again" '[ "$(sent)" = "dispatch #10 " ]'
rm -rf "$T/st/dispatch"; echo 3 > "$T/rc.6"; run
check "Q8 rc 3 (cap/pause): stop run, no marker" '[ "$(sent)" = "dispatch #6 " ] && [ ! -e "$T/st/dispatch/6" ]'
echo 5 > "$T/rc.6"; run
check "Q9 rc 5 (gh error): no marker, next card still tried" '[ "$(sent)" = "dispatch #6 dispatch #10 " ] && [ ! -e "$T/st/dispatch/6" ] && [ -e "$T/st/dispatch/10" ]'
echo 4 > "$T/rc.6"; run
check "Q10 rc 4 (has Plan/Brief): marker" '[ -e "$T/st/dispatch/6" ]'
rm -rf "$T/st/dispatch" "$T"/rc.*; echo 0 > "$T/rc.6"; run
check "Q11 rc 0 (labelled): marker" '[ -e "$T/st/dispatch/6" ]'
rm -rf "$T/st/dispatch"; L1_DISPATCH=0 run
check "Q12 off switch: nothing" '[ $rc = 0 ] && [ ! -e "$T/disp.log" ]'
mkdir -p "$T/st"; touch "$T/st/STOP-ALL"; run; rm "$T/st/STOP-ALL"
check "Q13 STOP-ALL: nothing" '[ $rc = 0 ] && [ ! -e "$T/disp.log" ]'
DISPATCH_PER_RUN=0 run
check "Q14 per-run 0: nothing" '[ ! -e "$T/disp.log" ]'

DISPATCH_PER_RUN=junk run
check "Q15 bad per-run: default 2" '[ "$(sent)" = "dispatch #6 dispatch #10 " ]'
rm -rf "$T/st/dispatch"; touch "$T/gh.fail"; run; rm "$T/gh.fail"
check "Q16 gh fails: rc 1, nothing sent" '[ $rc = 1 ] && [ ! -e "$T/disp.log" ]'
exec 9> "$T/st/dispatch.lock"; flock -s 9; run; exec 9>&-
check "Q17 second run while locked: quiet exit" '[ $rc = 0 ] && [ ! -e "$T/disp.log" ]'
run x
check "Q18 bad arg: rc 2" '[ $rc = 2 ]'
# #1499: a manager card IS sent, a no-label card and a blocked
# card are NOT (11 and 12 are P1 so they would sort first)
rm -rf "$T/st/dispatch" "$T"/rc.*
sed -i 's/"number":5,"status":"Queued","prio":2/"number":5,"status":"Queued","prio":1/' "$T/cards.json"
run
check "Q19 manager card is sent" 'grep -q "#5" "$T/disp.log"'
check "Q19b no-label card is not sent" '! grep -q "#11" "$T/disp.log" && [ ! -e "$T/st/dispatch/11" ]'
check "Q19c manager+blocked card is not sent" '! grep -q "#12" "$T/disp.log" && [ ! -e "$T/st/dispatch/12" ]'
check "Q20 board order: P1, newest first" '[ "$(sent)" = "dispatch #6 dispatch #5 " ]'
# #708: open worker-ok issues off the board get adopted (Queued).
# 20 worker-ok off board; 21 worker-ok + blocked; 22 no label;
# 5 worker-ok but on the board already. (gh lists open only.)
rm -rf "$T/st/dispatch"
cp "$T/issues.json" "$T/issues.orig"
cat > "$T/issues.json" <<'EOF'
[{"number":5,"title":"A","body":"a","labels":[{"name":"worker-ok"}]},
 {"number":20,"title":"G","body":"g","labels":[{"name":"worker-ok"}]},
 {"number":21,"title":"H","body":"h","labels":[{"name":"worker-ok"},{"name":"blocked"}]},
 {"number":22,"title":"I","body":"i","labels":[]}]
EOF
cp "$T/cards.json" "$T/cards.orig"
arun() { rm -f "$T/adopt.log"; run "$@"; }
adopted() { tr '\n' ' ' < "$T/adopt.log" 2>/dev/null; }
arun --dry-run
check "A1 dry run: says would adopt #20, adopts nothing" 'echo "$out" | grep -q "would adopt #20" && ! echo "$out" | grep -q "#21" && [ ! -e "$T/adopt.log" ]'
arun
check "A2 worker-ok off board: adopted once, logged" '[ "$(adopted)" = "20 " ] && echo "$out" | grep -q "^adopted #20$"'
check "A3 blocked, unlabelled, on-board: left alone" '! echo "$out" | grep -q "adopted #2[12]" && ! echo "$out" | grep -q "adopted #5"'
check "A4 adopted card is now on the board (Queued)" 'grep -q "\"number\": 20, \"status\": \"Queued\"" "$T/cards.json"'
arun
check "A5 second tick: nothing adopted" '[ ! -e "$T/adopt.log" ] && ! echo "$out" | grep -q adopted'
cp "$T/cards.orig" "$T/cards.json"; L1_DISPATCH=0 arun
check "A6 L1_DISPATCH=0 still adopts, sends nothing to L2" '[ "$(adopted)" = "20 " ] && [ ! -e "$T/disp.log" ]'
cp "$T/cards.orig" "$T/cards.json"; mkdir -p "$T/st"; touch "$T/st/STOP-ALL"; arun; rm "$T/st/STOP-ALL"
check "A7 STOP-ALL: nothing adopted" '[ ! -e "$T/adopt.log" ]'
touch "$T/adopt.fail"; arun; rm "$T/adopt.fail"
check "A8 adopt fails: logged, run goes on (rc 0)" '[ $rc = 0 ] && echo "$out" | grep -q "adopt #20: rc 1 boom" && ! echo "$out" | grep -q "^adopted"'
arun
check "A9 retried next tick after a failure" '[ "$(adopted)" = "20 " ]'
cp "$T/issues.orig" "$T/issues.json"; cp "$T/cards.orig" "$T/cards.json"
# #842: the board read accepts a copy up to TICK_CARDS_TTL old
printf '#!/bin/sh\necho "$BOARD_CARDS_TTL" >"%s/ttl"\ncat "%s/cards.json"\n' "$T" "$T" >"$T/cards2"
chmod +x "$T/cards2"
CARDS_CMD=$T/cards2 run --dry-run
check "A10 cards read sets BOARD_CARDS_TTL 120 (#842)" '[ "$(cat "$T/ttl")" = 120 ]'
TICK_CARDS_TTL=45 CARDS_CMD=$T/cards2 run --dry-run
check "A11 TICK_CARDS_TTL overrides (#842)" '[ "$(cat "$T/ttl")" = 45 ]'
# #842: the board copy may be 120 s old and another host may have
# labelled the card since: the live issue list wins (nothing sent)
cp "$T/issues.json" "$T/issues.keep"
cat > "$T/issues.json" <<'EOF'
[{"number":5,"title":"A","body":"a","labels":[{"name":"worker-ok"}]},
 {"number":6,"title":"B","body":"b","labels":[{"name":"manager"},{"name":"blocked"}]},
 {"number":10,"title":"E","body":"e","labels":[{"name":"manager"}]}]
EOF
echo 0 >"$T/rc.10"
cp "$T/cards.json" "$T/cards.keep"
run
check "A12 live labels (manager removed/blocked) beat stale copy (#842)" '[ "$(sent)" = "dispatch #10 " ]'
cp "$T/issues.keep" "$T/issues.json"; cp "$T/cards.keep" "$T/cards.json"
# #1284: 40 open Queued cards (#101-#140), newest first; a "no" is not
# asked again until the card changes (marks, same as Q3-Q7).
rm -rf "$T/st/dispatch" "$T"/rc.* "$T/disp.log"
python3 -I -c '
import json
c=[{"number":n,"status":"Queued","prio":3,"pin":False,"state":"OPEN","labels":["manager"]} for n in range(101,141)]
i=[{"number":n,"title":"T%d"%n,"body":"b","labels":["manager"]} for n in range(101,141)]
json.dump(c,open("'"$T"'/cards.json","w")); json.dump(i,open("'"$T"'/issues.json","w"))'
run
check "N1 40 cards: newest two first" '[ "$(sent)" = "dispatch #140 dispatch #139 " ]'
run
check "N2 'no' cards not re-asked: next two newest" '[ "$(sent)" = "dispatch #138 dispatch #137 " ]'
for _ in $(seq 18); do run; done
run
check "N3 after 40 asks, all marked: nothing sent" '[ ! -e "$T/disp.log" ]'
sed -i 's/"title": "T140", "body": "b"/"title": "T140", "body": "changed"/' "$T/issues.json"; run
check "N4 only the changed card is asked again" '[ "$(sent)" = "dispatch #140 " ]'
# a P1 card still goes before newer P3 cards
rm -rf "$T/st/dispatch"
sed -i 's/"number": 120, "status": "Queued", "prio": 3/"number": 120, "status": "Queued", "prio": 1/' "$T/cards.json"; run
check "N5 priority still first, then newest" '[ "$(sent)" = "dispatch #120 dispatch #140 " ]'
# #2084: repeated exit 5 parks a card (marker + one local item)
cat > "$T/sec" <<EOF
#!/bin/sh
echo "\$*" >> "$T/sec.log"
EOF
chmod +x "$T/sec"; export SECRETARY="$T/sec"
cat > "$T/disp" <<EOF
#!/bin/sh
echo "\$*" >> "$T/disp.log"
n=\$(echo "\$2" | tr -d '#')
echo "say refused for \$n" >&2
if [ -e "$T/rc.\$n" ]; then exit "\$(cat "$T/rc.\$n")"; fi
exit 1
EOF
rm -rf "$T/st/dispatch" "$T"/rc.* "$T/sec.log"
cat > "$T/cards.json" <<'EOF'
[{"number":31,"status":"Queued","prio":1,"pin":false,"state":"OPEN","labels":["manager"]},
 {"number":32,"status":"Queued","prio":2,"pin":false,"state":"OPEN","labels":["manager"]},
 {"number":33,"status":"Queued","prio":3,"pin":false,"state":"OPEN","labels":["manager"]}]
EOF
cat > "$T/issues.json" <<'EOF'
[{"number":31,"title":"P","body":"p","labels":["manager"]},
 {"number":32,"title":"Q","body":"q","labels":["manager"]},
 {"number":33,"title":"R","body":"r","labels":["manager"]}]
EOF
echo 5 > "$T/rc.31"; echo 5 > "$T/rc.32"
export DISPATCH_PER_RUN=1
run; run
check "E1 two exit-5 runs: retried, no marker, no item" '[ "$(sent)" = "dispatch #31 " ] && [ ! -e "$T/st/dispatch/31" ] && [ ! -e "$T/sec.log" ]'
run
check "E2 third exit 5: parked (marker, one item with error text)" '[ -e "$T/st/dispatch/31" ] && [ "$(wc -l < "$T/sec.log")" = 1 ] && grep -q "add-local alert Dispatch parked #31" "$T/sec.log" && grep -q "say refused for 31" "$T/sec.log"'
check "E3 parked run: next card gets the freed slot" '[ "$(sent)" = "dispatch #31 dispatch #32 " ]'
rm -f "$T/rc.32"; run
check "E4 parked card skipped, no second item" '[ "$(sent)" = "dispatch #32 " ] && [ "$(wc -l < "$T/sec.log")" = 1 ]'
sed -i 's/"body":"p"/"body":"p edited"/' "$T/issues.json"; run
check "E5 edited card is retried, count reset" '[ "$(sent)" = "dispatch #31 " ] && grep -q "\"count\": 1" "$T/st/dispatch/31.err"'
rm -f "$T/rc.31"; run
check "E6 a later answer clears the count" '[ "$(sent)" = "dispatch #31 " ] && [ ! -e "$T/st/dispatch/31.err" ]'
echo 5 > "$T/rc.31"; sed -i "s/p edited/p e2/" "$T/issues.json"; run; run
sed -i "s/p e2/p e3/" "$T/issues.json"; run
check "E7 2 errors, edit, 1 error: not parked (count per hash)" '[ "$(wc -l < "$T/sec.log")" = 1 ] && grep -q "\"count\": 1" "$T/st/dispatch/31.err"'
unset DISPATCH_PER_RUN
echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
