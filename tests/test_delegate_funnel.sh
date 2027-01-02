#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4980: delegate funnel deadlines, backpressure, limit is a skip.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T
fail=0
ok() { echo "ok - $1"; }
no() { echo "FAIL - $1"; fail=1; }
N=100000
row() { printf '{"key":"%s","t":%s,"text":"Plan: job %s. Steps: 1. a"%s}\n' "$1" "$2" "$1" "$3"; }
{
 row dl-00000001 $((N-1200)) ',"priority":"user"'   # user, filed 20 min
 row dl-00000002 $((N-1200)) ',"priority":"user"'   # user, carded 20 min (ok)
 row dl-00000003 $((N-2400)) ',"priority":"user"'   # user, carded 40 min
 row dl-00000004 $((N-18000)) ',"priority":"user"'  # user, started 5 h
 row dl-00000005 $((N-1200)) ''                     # other, filed 20 min
 row dl-00000006 $((N-90000)) ''                    # other, filed 25 h
} > "$T/delegate.jsonl"
cat > "$T/delegate-cards.jsonl" <<'J'
{"key":"dl-00000002","t":1,"state":"carded","card":"12"}
{"key":"dl-00000003","t":1,"state":"carded","card":"13"}
{"key":"dl-00000004","t":1,"state":"carded","card":"14"}
J
echo '{"items":[{"number":12,"status":"Queued","state":"OPEN"},{"number":13,"status":"Queued","state":"OPEN"},{"number":14,"status":"In progress","state":"OPEN"}]}' > "$T/c.json"
m=$("$R/tools/delegate-ledger" --missed --now $N --cards-cache "$T/c.json")
echo "$m" | grep -q '^dl-00000001 filed 20 15$' && ok "user filed over 15" || no "filed: $m"
echo "$m" | grep -q '^dl-00000002' && no "carded 20 min is fine: $m" || ok "carded under 30 not missed"
echo "$m" | grep -q '^dl-00000003 carded 40 30$' && ok "user carded not started over 30" || no "carded: $m"
echo "$m" | grep -q '^dl-00000004 started 300 240$' && ok "user started not merged over 4 h" || no "started: $m"
echo "$m" | grep -q '^dl-00000005' && no "other key 20 min not missed" || ok "other filed 20 min ok"
echo "$m" | grep -q '^dl-00000006 filed 1500 1440$' && ok "other filed over 24 h" || no "other: $m"
s=$("$R/tools/delegate-ledger" --summary --now $N --cards-cache "$T/c.json")
echo "$s" | grep -q 'funnel filed 3 carded 2 started 1 merged 0' && ok "summary stage counts" || no "funnel: $s"
# merged: card closed
echo '{"items":[{"number":14,"status":"Done","state":"CLOSED"}]}' > "$T/c2.json"
"$R/tools/delegate-ledger" --missed --now $N --cards-cache "$T/c2.json" | grep -q '^dl-00000004' && no "closed card missed" || ok "closed card is merged"
# backpressure: 41 fresh pending keys hold a non-user key, not a user key
T2=$(mktemp -d); trap 'rm -rf "$T" "$T2"' EXIT
now=$(date +%s)
for i in $(seq 1 41); do printf '{"key":"dl-%08x","t":%s,"text":"Plan: j%s. Steps: 1. a"}\n' $i $((now-60)) $i; done > "$T2/delegate.jsonl"
SPEC='Plan: new thing. Step 1: write it. Files: a.py. Done when: the test passes.'
out=$(STATE_DIR=$T2 "$R/tools/delegate" "$SPEC" 2>&1)
echo "$out" | grep -q 'pipe is full' && tail -1 "$T2/delegate.jsonl" | grep -q '"held": true' && ok "full pipe holds non-user key" || no "hold: $out"
printf '{"prompt":"Please build the funnel now and make it work"}' | STATE_DIR=$T2 python3 -I "$R/modules/claude/continuous-work/post-direct-chat.py"
at=$(python3 -I -c 'import json,sys;print(json.loads(open(sys.argv[1]).readline())["at"])' "$T2/direct-chats.jsonl")
out=$(STATE_DIR=$T2 "$R/tools/delegate" "$SPEC Two." --priority user --quote-chat "$at" 2>&1)
echo "$out" | grep -q 'pipe is full' && no "user key held: $out" || ok "user key passes a full pipe"
tail -1 "$T2/delegate.jsonl" | grep -q held && no "user row held" || ok "user row not held"
# held key is not filed by the filer
STATE_DIR=$T2 "$R/tools/delegate-ledger" | grep -q 'pending planner: held' && ok "held row stays with planner" || no "held state"
# limit is a skip: no retry row, no dead; a dead-by-limit key is requeued
T3=$(mktemp -d); trap 'rm -rf "$T" "$T2" "$T3"' EXIT
row dl-0000000a $(( $(date +%s)-600 )) '' > "$T3/delegate.jsonl"
row dl-0000000b $(( $(date +%s)-600 )) '' >> "$T3/delegate.jsonl"
echo '{"key":"dl-0000000b","t":5,"state":"dead","reason":"retries exhausted: API rate limit already exceeded"}' > "$T3/delegate-cards.jsonl"
printf '#!/bin/sh\necho "GraphQL: API rate limit already exceeded" >&2\nexit 1\n' > "$T3/board"; chmod +x "$T3/board"
printf '#!/bin/sh\nexit 0\n' > "$T3/find"; chmod +x "$T3/find"
printf '#!/bin/sh\necho "[]"\n' > "$T3/cj"; chmod +x "$T3/cj"
out=$(STATE_DIR=$T3 DELEGATE_BOARD=$T3/board DELEGATE_FIND_ANY=$T3/find DELEGATE_CARDS_CMD=$T3/cj "$R/tools/file-delegate-cards" 2>&1)
echo "$out" | grep -q 'dl-0000000b re-queued' && ok "limit-dead key re-queued" || no "requeue: $out"
echo "$out" | grep -q 'skipped: API limit' && ok "limit skipped" || no "skip: $out"
grep -q '"state": "retry"' "$T3/delegate-cards.jsonl" && no "limit counted as retry" || ok "no retry row for a limit"
grep -q '"state": "dead"' <(tail -n +2 "$T3/delegate-cards.jsonl") && no "dead after limit" || ok "no dead after limit"
exit $fail
