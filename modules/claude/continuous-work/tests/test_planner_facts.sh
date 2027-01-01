#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034
# Card 3350 (#1728): show-session-facts.sh prints one "Planner 24h:" line from
# local files; a missing file shows unknown and the hook exits 0.
# Usage: bash tests/test_planner_facts.sh [FACTS_SCRIPT]
export SESSION_HEADLESS=0
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
F=${1:-$HERE/show-session-facts.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export HOME=$T PLANNER_STATE_DIR=$T/planner STATE_DIR=$T/state PROJECT_DIR=$T/p BOARD_CMD='' SECRETARY_CMD='' \
  SYSTEMCTL_CMD=true SNAPSHOT_LOG=$T/snap.log PACE_CMD='' MEMHOGS_CMD='' FLEET_BUSY_CMD='' \
  GROUP_STATUS_CMD='' BOARD_CARDS_CACHE=$T/cards.json
mkdir -p "$STATE_DIR" "$PLANNER_STATE_DIR" "$PROJECT_DIR"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: ${out:-}"; fail=$((fail+1)); fi; }
run() { out=$(sh "$F" </dev/null 2>&1); rc=$?; line=$(printf '%s\n' "$out" | grep 'Planner 24h' || true); }

run
check "1 all files missing: unknown parts" '[ "$line" = "- Planner 24h: P0 cards unknown (planner unknown, manager unknown, adopted unknown); fast path unknown; delegate open unknown; last tick unknown" ]'
check "2 all files missing: hook exits 0" '[ "$rc" = 0 ]'

now=$(date +%s)
cat > "$T/cards.json" <<JSON
{"items": [
 {"number": 11, "state": "OPEN", "title": "#11 plan-key-aa job", "labels": ["p0-of-1728"]},
 {"number": 12, "state": "CLOSED", "title": "#12 other job", "labels": []},
 {"number": 13, "state": "OPEN", "title": "#13 plan-key-aa old", "labels": ["p0-of-1728"]}]}
JSON
stamp() { date -d "@$((now-$1))" '+%F %T'; }
{ echo "$(stamp 7200) split: #1728 by claude1: #11"
  echo "$(stamp 108000) split: #1728 by claude2: #13"
  echo "$(stamp 60) split: #99 by claude2: #12"; } > "$STATE_DIR/claude-work.log"
printf '{"t": %s}\n{"t": %s}\n{"t": %s}\n' $((now-100)) $((now-90000)) $((now-5)) > "$STATE_DIR/route-adopted.jsonl"
# real writers: tools/delegate rows and start-planner-run log_row rows
DEL=$HERE/../../../tools/delegate
SPR=$HERE/../../runner/start-planner-run
k1=$(STATE_DIR=$STATE_DIR python3 "$DEL" --draft "job one") || exit 1
k2=$(STATE_DIR=$STATE_DIR python3 "$DEL" --draft "job two") || exit 1
python3 - "$SPR" "$PLANNER_STATE_DIR" "$now" <<'PY'
import sys, importlib.machinery, importlib.util
ld = importlib.machinery.SourceFileLoader("spr", sys.argv[1])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("spr", ld)); ld.exec_module(m)
n = int(sys.argv[3])
m.log_row(sys.argv[2], "skipped", now=n - 3000)
m.log_row(sys.argv[2], "posted", keys=["plan-key-aa", "plan-key-bb", "plan-key-cc"], now=n - 60, spec=2)
m.log_row(sys.argv[2], "posted", keys=["old"], now=n - 90000, spec=1)
PY
# card 9 (closed) names k2 in its title: only k1 is open
python3 - "$T/cards.json" "$k2" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
d["items"].append({"number": 9, "state": "CLOSED", "title": "#9 Do it " + sys.argv[2], "labels": []})
json.dump(d, open(sys.argv[1], "w"))
PY
run
want="- Planner 24h: P0 cards 1 (planner 1, manager 0, adopted 2); fast path 2 of 3 keys 24h; delegate open 1 (oldest 0m); last tick posted at $(date -d @$((now-60)) '+%H:%M %Z')"
check "3 all files: full line" '[ "$line" = "$want" ]'
check "4 all files: exit 0" '[ "$rc" = 0 ]'

check "5 ticks are read from PLANNER_STATE_DIR, not STATE_DIR" '[ ! -e "$STATE_DIR/planner-ticks.jsonl" ]'
rm -f "$STATE_DIR/delegate.jsonl"
run
check "6 one file missing: only its part is unknown" 'case "$line" in *"P0 cards 1 "*"delegate open unknown; last tick posted at"*) true ;; *) false ;; esac'
printf 'garbage\n' > "$PLANNER_STATE_DIR/planner-ticks.jsonl"
run
check "7 garbage file: unknown, exit 0" 'case "$line" in *"last tick unknown") [ "$rc" = 0 ] ;; *) false ;; esac'

# card 11 filed 2 h ago is planner; a manager card has no key in its title
sed -i 's/plan-key-aa job/plain job/' "$T/cards.json"
printf '{"t": %s, "keys": ["plan-key-aa"]}\n' "$now" > "$PLANNER_STATE_DIR/planner-ticks.jsonl"
run
check "8 title without a key: manager" 'case "$line" in *"P0 cards 1 (planner 0, manager 1,"*) true ;; *) false ;; esac'
# #4588: the newest tick row's refused keys show with the first reason, cut to 120
python3 - "$PLANNER_STATE_DIR/planner-ticks.jsonl" "$now" <<'PY'
import json, sys
n = int(sys.argv[2])
row = {"t": n, "result": "posted", "keys": ["k1"],
       "refused": {"plan-key-bb": ["no evidence entry for " + "z" * 200, "second"]}}
open(sys.argv[1], "w").write(json.dumps(row) + "\n")
PY
run
check "9 refused key and first reason (cut to 120) on the line" 'case "$line" in *"; refused plan-key-bb (no evidence entry for zzz"*"zz)") [ "${#line}" -lt 400 ] && ! printf %s "$line" | grep -q second ;; *) false ;; esac'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
