#!/usr/bin/env bash
# Tests (#2009): tools/route-act appends one row to card-starts.jsonl
# for action "now" only, on a fake board; a quick repeat adds none.
# Usage: bash tests/test_route_act_card_starts.sh
# shellcheck disable=SC2016
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
RA=${ROUTE_ACT:-$ROOT/tools/route-act}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
printf 'REPO=own/work\nPUBLIC_REPO=own/pub\n' > "$T/board.env"
for f in board secretary gh; do printf '#!/bin/sh\nexit 0\n' > "$T/$f"; chmod +x "$T/$f"; done
export BOARD=$T/board SECRETARY=$T/secretary GH=$T/gh BOARD_CONFIG=$T/board.env STATE_DIR=$T/state
mkdir -p "$T/state/status"
F=$T/state/card-starts.jsonl
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
rows() { [ -f "$F" ] && wc -l < "$F" || echo 0; }

bash "$RA" move 5 Queued >/dev/null 2>&1
bash "$RA" agent 5 w1 >/dev/null 2>&1
bash "$RA" note 5 hi >/dev/null 2>&1
bash "$RA" status 5 w1 >/dev/null 2>&1
bash "$RA" release 5 w1 >/dev/null 2>&1
check "1 other actions write no row" '[ "$(rows)" = 0 ]'
bash "$RA" now 5 w1 >/dev/null 2>&1
check "2 now writes one row" '[ "$(rows)" = 1 ]'
check "3 row is {t, card}" 'python3 -I -c "import json,sys;r=json.loads(open(sys.argv[1]).readline());assert r[\"card\"]==5 and r[\"t\"]>0" "$F"'
bash "$RA" now 5 w1 >/dev/null 2>&1
check "4 quick repeat of same card adds none" '[ "$(rows)" = 1 ]'
bash "$RA" now 6 w1 >/dev/null 2>&1
check "5 another card adds a row" '[ "$(rows)" = 2 ]'
# #2019: verify-merged runs board verify with the PR's test steps
printf '#!/bin/sh\necho "$@" >> %s/board.log\n' "$T" > "$T/board"
printf '#!/bin/sh\n[ -e %s/nobody ] && exit 0\nprintf "x\\n\\n## How to test\\n1. Open it.\\nTap ok if it works, problem if not.\\n"\n' "$T" > "$T/gh"
bash "$RA" verify-merged 5 u/pull/60 >/dev/null 2>&1
check "6 verify-merged -> board verify --test" 'grep -q "^verify 5 --test" "$T/board.log"'
touch "$T/nobody"; : > "$T/board.log"
bash "$RA" verify-merged 5 u/pull/60 >/dev/null 2>&1
check "7 no How to test -> --no-test" 'grep -q "^verify 5 --no-test" "$T/board.log"'
: > "$T/board.log"
: > "$T/board.log"
bash "$RA" verify 5 /x/5.out >/dev/null 2>&1
check "8a verify N OUT names the output (#3886)" 'grep -q "^verify 5 .*worker output /x/5.out" "$T/board.log"'
: > "$T/board.log"
check "8 bad PR url -> refused" '! bash "$RA" verify-merged 5 nopr >/dev/null 2>&1 && [ ! -s "$T/board.log" ]'
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
