#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #5247: a refile of a user key keeps priority user (delegate, ledger
# band, the #5002 sweep, the summary's "USER CARDS WITHOUT P1").
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T DELEGATE_BOARD=$T/board DELEGATE_FIND_ANY=$T/find
export DELEGATE_CARDS_CMD=$T/cards ROUTE_ACT=$T/act LOG_P0_ACTION=$T/lg
fail=0
ok() { echo "ok - $1"; }
no() { echo "FAIL - $1"; fail=1; }
echo '{"card": 1728}' > "$T/P0"
printf '#!/bin/sh\nexit 0\n' > "$T/find"
printf '#!/bin/sh\necho "$*" >> "$STATE_DIR/acts"\nexit 0\n' > "$T/act"
printf '#!/bin/sh\necho "$*" >> "$STATE_DIR/logs"\n' > "$T/lg"
printf '#!/bin/sh\ncat "$STATE_DIR/cards.json"\n' > "$T/cards"
chmod +x "$T"/find "$T"/act "$T"/lg "$T"/cards
printf '{"key":"dl-aaaaaaaa","t":1000,"text":"Plan: job A. Steps: 1. a","priority":"user"}\n' > "$T/delegate.jsonl"
# 1. tools/delegate: refile text gets priority user; a plain text does not
k=$("$R/tools/delegate" "Plan: refile dl-aaaaaaaa as a sharper job. Step 1: b. Files: tools/x. Done when: c" 2>"$T/err")
grep -q "priority user kept" "$T/err" && grep "$k" "$T/delegate.jsonl" | grep -q '"priority": "user"' \
  && ok "refile keeps priority user" || no "delegate: $(cat "$T/err")"
k2=$("$R/tools/delegate" "Plan: unrelated tidy that mentions dl-aaaaaaaa. Step 1: b. Files: tools/x. Done when: c" 2>&1)
grep "${k2##*$'\n'}" "$T/delegate.jsonl" | grep -q '"priority"' && no "plain mention got priority" || ok "plain mention stays normal"
# 2. ledger: an old row of a refile (no priority) is band 0
printf '{"key":"dl-cccccccc","t":2000,"text":"Plan: this refiles dl-aaaaaaaa. Steps: 1. z"}\n' >> "$T/delegate.jsonl"
"$R/tools/delegate-ledger" --now 4000 > /dev/null
python3 -I -c "
import sys; sys.path.insert(0, '$R/tools')
import delegate_ledger as d
print(d.ledger()['dl-cccccccc']['band'])" | grep -qx 0 && ok "ledger band 0 for refile row" || no "band"
# 3. sweep: the refile's card gets P1 and p0-of-1728
cat > "$T/cards.json" <<'J'
[{"number":1728,"state":"OPEN","status":"Queued","labels":[],"title":"P0"},
 {"number":4926,"state":"OPEN","status":"Queued","labels":["process"],"title":"dl-cccccccc: refile"}]
J
"$R/tools/file-delegate-cards" --clock --now 2500 > "$T/out" 2>&1
grep -q "4926" "$T/acts" && ok "sweep labels refile card" || no "sweep: $(cat "$T/out" "$T/acts" 2>&1)"
# 4. summary names a user card without P1
printf '{"key":"dl-cccccccc","t":2100,"state":"carded","card":"4926"}\n' > "$T/delegate-cards.jsonl"
printf '{"items":[{"number":4926,"state":"OPEN","status":"Queued","labels":["process"],"title":"dl-cccccccc: x"}]}' > "$T/cc.json"
"$R/tools/delegate-ledger" --summary --now 4000 --cards-cache "$T/cc.json" | grep -q "USER CARDS WITHOUT P1: #4926" \
  && ok "summary flags card without P1" || no "summary"
exit $fail
