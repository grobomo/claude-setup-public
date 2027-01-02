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
out=$(python3 -I "$C")
ck "1 cards-json-cached is a thin alias: runs board cards-json" '[ "$(cat "$T/calls")" = cards-json ] && case $out in *live*) true;; *) false;; esac'
rm -f "$T/calls"
# #4913: the copy-age rule lives in tools/board; gh must never run
printf '#!/bin/sh\necho gh >> %s/gh-calls; exit 1\n' "$T" > "$T/gh"; chmod +x "$T/gh"
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' > "$T/board.env"
bj() { GH=$T/gh GH_LIMIT_DIR=$T/gl BOARD_CONFIG=$T/board.env BOARD_SNAPSHOT=$T/snap BOARD_LOCK_WAIT=1 python3 -I "$R/tools/board" cards-json 2>/dev/null; }
touch -d "200 seconds ago" "$BOARD_CARDS_CACHE"; out=$(bj); export out
ck "2 board cards-json, copy 200 s old: rows from copy, zero gh calls" '[ ! -e "$T/gh-calls" ] && case $out in *'"'"'"number": 5'"'"'*) true;; *) false;; esac && case $out in *draft*) false;; *) true;; esac && case $out in *'"'"'"iu": "z"'"'"'*) true;; *) false;; esac'  # #5253: iu is a card_row key now
touch -d "10 minutes ago" "$BOARD_CARDS_CACHE"; bj >/dev/null
ck "3 copy older than 300 s: gh read" '[ -e "$T/gh-calls" ]'
rm -f "$T/gh-calls"; touch -d "100 seconds ago" "$BOARD_CARDS_CACHE"; touch "$BOARD_CARDS_CACHE.wrote"; bj >/dev/null
ck "4 board wrote after the copy: gh read" '[ -e "$T/gh-calls" ]'
rm -f "$T/gh-calls" "$BOARD_CARDS_CACHE.wrote"; touch -d "100 seconds ago" "$BOARD_CARDS_CACHE"
BOARD_CARDS_JSON_TTL=60 bj >/dev/null
ck "5 BOARD_CARDS_JSON_TTL=60, copy 100 s: gh read" '[ -e "$T/gh-calls" ]'
rm -f "$T/gh-calls"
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
# #5211: p0-support fallback read: twice in a row makes one board call
PS=$R/modules/claude/continuous-work/p0-support.py
cat > "$T/pyt.py" <<'EOS'
import importlib.util, sys, time
spec = importlib.util.spec_from_file_location("p0s", sys.argv[1]); m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
now = time.time()
m.fresh_cards(now); m.fresh_cards(now + 5)
EOS
rm -f "$T/calls"; mkdir -p "$T/p0st"
STATE_DIR=$T/p0st BOARD_CARDS_CACHE=$T/none.json P0_BOARD_CMD=$T/board python3 -I "$T/pyt.py" "$PS"
ck "13 p0-support, no copy, failed read: 2nd run makes no board call" '[ "$(grep -c cards-json "$T/calls")" = 1 ]'
# #5211: the detached refresh names itself, not systemd
ck "14 board refresh sets GH_LIMIT_PARENT" 'grep -q "GH_LIMIT_PARENT=\"board-refresh\"" "$R/tools/board"'
ck "15 parent_name honours GH_LIMIT_PARENT" '[ "$(GH_LIMIT_PARENT=board-refresh python3 -I -c "import sys; sys.path.insert(0, sys.argv[1]); import gh_limit; print(gh_limit.parent_name())" "$R/tools")" = board-refresh ]'
exit $fail
