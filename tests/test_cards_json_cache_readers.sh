#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4746: cards-json readers use the shared copy (a reader run twice makes zero
# gh calls the second time) and sync-now runs only when its inputs changed.
R="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ck() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi; }
# fake board: counts its calls; cards-json prints one row
cat > "$T/board" <<EOS
#!/bin/sh
echo "\$1" >> "$T/calls"
[ "\$1" = cards-json ] && echo '[{"number":9,"status":"Now","prio":3,"pin":false,"state":"OPEN","labels":[],"agent":null,"updated":"x","title":"live"}]'
exit 0
EOS
chmod +x "$T/board"
export CARDS_CACHED_BOARD=$T/board BOARD_CARDS_CACHE=$T/cards-v2.json STATE_DIR=$T/st
mkdir -p "$STATE_DIR"
cat > "$BOARD_CARDS_CACHE" <<'EOS'
{"v":2,"status":[],"t":1,"items":[{"number":5,"status":"Queued","prio":3,"pin":false,"state":"OPEN","labels":["a"],"agent":null,"updated":"u","title":"t","iu":"z"},{"number":null,"status":"Now","title":"draft"}]}
EOS
C=$R/tools/cards-json-cached
out=$(python3 -I "$C"); out2=$(python3 -I "$C"); export out out2
ck "1 fresh copy: rows come from it, drafts and iu dropped" '[ "$out" = "$(python3 -c "import json;print(json.dumps([{\"number\":5,\"status\":\"Queued\",\"prio\":3,\"pin\":False,\"state\":\"OPEN\",\"labels\":[\"a\"],\"agent\":None,\"updated\":\"u\",\"title\":\"t\"}]))")" ]'
ck "2 run twice: zero board (gh) calls" '[ ! -e "$T/calls" ] && [ "$out" = "$out2" ]'
touch -d "10 minutes ago" "$BOARD_CARDS_CACHE"
out=$(python3 -I "$C"); export out
ck "3 copy older than 300 s: board read" '[ "$(cat "$T/calls")" = cards-json ] && case $out in *live*) true;; *) false;; esac'
rm -f "$T/calls"; touch "$BOARD_CARDS_CACHE"; python3 -I -c "import os;os.utime('$BOARD_CARDS_CACHE',(0,0))"
python3 -I "$C" >/dev/null
ck "4 copy marked stale (mtime 0): board read" '[ "$(cat "$T/calls")" = cards-json ]'
rm -f "$T/calls"; touch "$BOARD_CARDS_CACHE"; sleep 1; touch "$BOARD_CARDS_CACHE.wrote"
python3 -I "$C" >/dev/null
ck "5 board wrote after the copy: board read" '[ "$(cat "$T/calls")" = cards-json ]'
rm -f "$T/calls" "$BOARD_CARDS_CACHE.wrote"; echo garbage > "$BOARD_CARDS_CACHE"
python3 -I "$C" >/dev/null
ck "6 bad copy: board read" '[ "$(cat "$T/calls")" = cards-json ]'
for f in tools/dispatch-queued-cards tools/check-queued-cards tools/assignments-board modules/pain/producers/state-mismatch; do
  ck "7 $f reads via cards-json-cached" 'grep -q cards-json-cached "$R/$f"'
done
# sync-now gate
G=$R/modules/claude/continuous-work/sync_now_gate.py
rm -f "$T/calls"; printf '#!/bin/sh\necho "1 w"\n' > "$T/now"; chmod +x "$T/now"
export SYNC_GATE_NOW_CMD=$T/now ROUTE_DB=$T/none.db GH_LIMIT_DIR=$T/gl
python3 -I "$G" "$T/board"; python3 -I "$G" "$T/board"; python3 -I "$G" "$T/board"
ck "8 sync-now x3, same inputs: one call" '[ "$(grep -c sync-now "$T/calls")" = 1 ]'
printf '#!/bin/sh\necho "2 w"\n' > "$T/now"
python3 -I "$G" "$T/board"
ck "9 a task line changed: sync-now runs again" '[ "$(grep -c sync-now "$T/calls")" = 2 ]'
echo '{"card": 7}' > "$STATE_DIR/P0"; python3 -I "$G" "$T/board"
ck "10 P0 file changed: sync-now runs" '[ "$(grep -c sync-now "$T/calls")" = 3 ]'
touch -d "40 minutes ago" "$STATE_DIR/sync-now-gate.stamp"; python3 -I "$G" "$T/board"
ck "11 last good run over 30 min old: runs" '[ "$(grep -c sync-now "$T/calls")" = 4 ]'
mkdir -p "$T/gl"; echo $(( $(date +%s) + 600 )) > "$T/gl/blocked-until"; echo changed > "$STATE_DIR/P0"
python3 -I "$G" "$T/board"
ck "12 gh rate-limit blocked: skipped, no call" '[ "$(grep -c sync-now "$T/calls")" = 4 ]'
exit $fail
