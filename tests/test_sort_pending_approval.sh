#!/bin/bash
# shellcheck disable=SC2016  # eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4773: sort-pending-approval + p0-support approval-age info vs break.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T/s QUEUE_DIR=$T/q PLANNER_STATE_DIR=$T/p
export BOARD_CARDS_CACHE=$T/cards.json BOARD_CMD=$T/board
export BOARD_CARDS_CMD=$T/cardsjson P0_BOARD_CMD=/bin/false
export P0_AUTOSORT=0  # sorting runs by hand below; one test turns it on
mkdir -p "$T/s" "$T/q" "$T/p"
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1: ${out:-}"; fail=$((fail+1)); fi; }
NOW=$(date +%s)
cards() { # args: number:hours_old ...
  python3 -I - "$@" <<P
import sys, json, time
now = $NOW
it = []
for a in sys.argv[1:]:
    n, h = a.split(":")
    ts = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(now - int(h) * 3600))
    it.append({"number": int(n), "state": "OPEN", "status": "Pending approval",
               "status_at": ts, "updated": ts})
json.dump({"items": it}, open("$BOARD_CARDS_CACHE", "w"))
json.dump(it, open("$T/items.json", "w"))
P
  printf '#!/bin/sh\ncat %s\n' "$T/items.json" > "$T/cardsjson"; chmod +x "$T/cardsjson"
}
printf '#!/bin/sh\necho "$@" >> %s/board.log\n' "$T" > "$T/board"; chmod +x "$T/board"
printf '# x\n# needs-input: paste\ngsu-file a b c\n' > "$T/q/1.steps"
printf '# x\ngsu-file a b c\n' > "$T/q/2.steps"
printf '# x\ngsu-file a b c\n' > "$T/q/3.steps"
printf '3 2\n' > "$T/q/superseded.txt"
facts() { python3 -I "$D/modules/claude/continuous-work/p0-support.py" --facts; }
sortit() { python3 -I "$D/tools/sort-pending-approval" "$@"; }

cards 1:200 2:200
sortit --no-close >/dev/null
out=$(facts)
t "user-only 200h cards: no rule break" '! grep -q "none for approval-age" <<<"$out"'
t "user-only: info line" 'grep -q "2 user-only, oldest 200 h, waits silently (0069)" <<<"$out"'
t "record has bucket 4 for the needs-input card" 'grep -q "\"bucket\": 4" "$T/s/pending-approval-sort.json"'

cards 9:13
sortit --no-close >/dev/null
t "no-steps card is bucket 1 in the record" 'grep -q "\"bucket\": 1" "$T/s/pending-approval-sort.json"'
out=$(facts); t "bucket 1 card 13h old: rule break" 'grep -q "none for approval-age" <<<"$out"'

rm -f "$T/s/pending-approval-sort.json"
cards 8:13
out=$(facts); t "13h card with no record (unsorted): rule break" 'grep -q "none for approval-age" <<<"$out"'

cards 3:200
sortit --no-close >/dev/null; out=$(facts)
t "bucket 3 card: rule break until closed" 'grep -q "none for approval-age" <<<"$out"'
sortit >/dev/null
out=$(cat "$T/board.log" 2>/dev/null)
t "bucket 3 closed via board drop naming newer card" 'grep -q "drop 3 superseded by #2" <<<"$out"'

rm -f "$T/s/pending-approval-sort.json"
cards 1:200
sortit --no-close >/dev/null
python3 -I - <<P
import json
p = "$T/s/pending-approval-sort.json"
r = json.load(open(p)); r["1"]["sorted_at"] = $NOW - 3600 * 300
json.dump(r, open(p, "w"))
P
out=$(facts); t "card updated after sorting counts as unsorted" 'grep -q "none for approval-age" <<<"$out"'
rm -f "$T/s/pending-approval-sort.json"
cards 1:200
out=$(P0_AUTOSORT=1 facts)
t "autosort: missing record is written by p0-support" '[ -s "$T/s/pending-approval-sort.json" ]'
t "autosort: user-only card then waits silently" '! grep -q "none for approval-age" <<<"$out"'
rm -f "$T/s/pending-approval-sort.json" "$T/board.log"
cards 3:200
out=$(P0_AUTOSORT=1 facts)
t "autosort never closes a bucket 3 card" '[ ! -s "$T/board.log" ]'
echo "pass=$pass fail=$fail"; [ "$fail" = 0 ]
