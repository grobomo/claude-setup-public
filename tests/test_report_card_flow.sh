#!/usr/bin/env bash
# shellcheck disable=SC2015  # ok() always returns 0
# Tests for tools/report-card-flow (#913): fixed cards via
# --from-json and a fixed router history; no network.
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=$HERE/tools/report-card-flow
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0 fail=0
ok() { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL: $1"; }
has() { grep -qF -- "$2" <<<"$OUT" && ok || bad "$1: no '$2' in: $OUT"; }
# NOW = 2026-12-10T00:00:00Z
export NOW=1796860800 ROUTER_HISTORY=$T/rh.jsonl
cat > "$T/cards.json" <<'J'
[
 {"number":1,"title":"w","created":"2026-12-09T00:00:00Z",
  "closed":null,"labels":["worker-ok"],"moves":[
  ["2026-12-09T00:00:00Z","","Queued"],
  ["2026-12-09T01:00:00Z","Queued","Now"],
  ["2026-12-09T02:00:00Z","Now","Verify"]]},
 {"number":2,"title":"rework","created":"2026-12-09T00:00:00Z",
  "closed":null,"labels":[],"moves":[
  ["2026-12-09T00:00:00Z","","Queued"],
  ["2026-12-09T03:00:00Z","Queued","Now"],
  ["2026-12-09T04:00:00Z","Now","Verify"],
  ["2026-12-09T05:00:00Z","Verify","Queued"],
  ["2026-12-09T06:00:00Z","Queued","Now"],
  ["2026-12-09T07:00:00Z","Now","Verify"]]},
 {"number":3,"title":"bounce","created":"2026-12-09T00:00:00Z",
  "closed":null,"labels":[],"moves":[
  ["2026-12-09T00:00:00Z","","Verify"],
  ["2026-12-09T00:05:00Z","Verify","Queued"],
  ["2026-12-09T00:06:00Z","Queued","Verify"]]},
 {"number":5,"title":"slow undo","created":"2026-12-09T00:00:00Z",
  "closed":null,"labels":[],"moves":[
  ["2026-12-09T00:00:00Z","","Queued"],
  ["2026-12-09T01:00:00Z","Queued","Now"],
  ["2026-12-09T03:00:00Z","Now","Queued"]]},
 {"number":6,"title":"old flap (#968)","created":"2026-11-01T00:00:00Z",
  "closed":null,"labels":[],"moves":[
  ["2026-11-01T00:00:00Z","","Queued"],
  ["2026-11-01T01:00:00Z","Queued","Now"],
  ["2026-11-01T01:10:00Z","Now","Queued"]]},
 {"number":4,"title":"old","created":"2026-11-01T00:00:00Z",
  "closed":null,"labels":[],"moves":[
  ["2026-11-01T00:00:00Z","","Queued"]]}
]
J
# beat 1 is 2 h before beat 2: it counts 15 min (MAX_GAP);
# beat 2 is 10 min before NOW
{ echo '{"time":1796853600,"workers":{"a":{"state":"busy"},"b":{"state":"no-cards"}}}'
  echo '{"time":1796860200,"workers":{"a":{"state":"busy"},"b":{"state":"busy"}}}'
  echo 'not json'; } > "$T/rh.jsonl"
OUT=$("$S" --from-json "$T/cards.json" --days 7); rc=$?
[ "$rc" = 0 ] && ok || bad "rc $rc"
has worker-cycle "worker cards: median 2.0 h, p90 2.0 h (n=1)"
has manager-cycle "manager cards: median 2.0 h, p90 4.0 h (n=2)"
has wait "Queued -> Now): median 1.0 h"
has rework "rework: 1 of 3 verified"
has rework-card "(33 %): #2"
has flow "flow: 4 new cards, 3 first reached"
has flaps "board flaps (a move undone within 30 min): 1"  # #6 is outside
has states "worker time: busy 70 %, no-cards 30 %"
OUT=$(ROUTER_HISTORY=$T/none "$S" --from-json "$T/cards.json")
has no-history "worker time: no data"
# --json (#936): the same numbers as data, for the comms app
OUT=$("$S" --from-json "$T/cards.json" --days 7 --json)
J() { python3 -I -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if ('"$1"') else 1)' <<<"$OUT"; }
J 'd["cycle"]["worker"]=={"n":1,"median":7200,"p90":7200}' && ok || bad "json worker: $OUT"
J 'd["cycle"]["manager"]["n"]==2 and d["cycle"]["manager"]["p90"]==14400' && ok || bad "json manager"
J 'd["verified"]==3 and d["rework"]==1 and d["rework_pct"]==33 and d["rework_cards"]==[2]' && ok || bad "json rework"
J 'd["workers"]=={"busy":70,"no-cards":30} and d["flaps"]==1' && ok || bad "json workers"
OUT=$(ROUTER_HISTORY=$T/none "$S" --from-json "$T/cards.json" --json)
J 'd["workers"]=={}' && ok || bad "json no history"
"$S" --days 0 >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && ok || bad "days 0 rc $rc"
"$S" --bogus >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && ok || bad "bogus rc $rc"
echo "passed=$pass failed=$fail"
[ "$fail" = 0 ]
