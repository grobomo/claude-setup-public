#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4837: the hourly job runs the sorter in closing mode.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T/s QUEUE_DIR=$T/q BOARD_CMD=$T/board BOARD_CARDS_CMD=$T/cardsjson HOME=$T/h
mkdir -p "$T/s" "$T/q" "$T/h"
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
ts=$(date -u +%Y-%m-%dT%H:%M:%SZ)
python3 -I -c "
import json
json.dump([{'number':n,'state':'OPEN','status':'Pending approval','updated':'$ts'} for n in (3,1,2)], open('$T/items.json','w'))"
printf '#!/bin/sh\ncat %s\n' "$T/items.json" > "$T/cardsjson"
printf '#!/bin/sh\necho "$@" >> %s/board.log\n' "$T" > "$T/board"
chmod +x "$T/cardsjson" "$T/board"
printf '3 9\n' > "$T/q/superseded.txt"
printf '# x\n# needs-input: paste\nx\n' > "$T/q/2.steps"
J=$D/modules/clock/user-jobs-fast.d/sort-pending-approval-close
# shellcheck disable=SC2034,SC2016
out=$(bash "$J" --run)
t "superseded card dropped naming newer" 'grep -q "^drop 3 superseded by #9" "$T/board.log"'
t "only bucket 3 dropped" '[ "$(wc -l < "$T/board.log")" = 1 ]'
t "bucket 1 logged" 'grep -q "#1 bucket 1" <<<"$out"'
# drift: drop failed earlier -> next run retries
rm -f "$T/board.log"
bash "$J" --run >/dev/null
t "retry after earlier sort: dropped again" 'grep -q "^drop 3 " "$T/board.log"'
t "job file is hourly (fast lane, every 60 x 1 min tick)" 'grep -q "\"every\": 60" "$J.json"'
echo "pass=$pass fail=$fail"; [ "$fail" = 0 ]
