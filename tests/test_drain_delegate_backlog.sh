#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4880: tools/drain-delegate-backlog gives the backlog an owner: closed
# card and superseded draft go dead, a live draft becomes a full spec; the
# facts line warns when the backlog grows.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T DELEGATE_CARDS_CMD=$T/cards
fail=0
ok() { echo "ok - $1"; }
no() { echo "FAIL - $1"; fail=1; }
cat > "$T/cards" <<'C'
#!/bin/sh
cat "$STATE_DIR/cards.json"
C
chmod +x "$T/cards"
echo '[{"number":11,"title":"dl-00000001: old job.","state":"CLOSED"},{"number":12,"title":"other","state":"OPEN"}]' > "$T/cards.json"
NOW=1000000
cat > "$T/delegate.jsonl" <<J
{"key":"dl-00000001","t":$((NOW-9000)),"text":"fix the thing in the filer, a draft"}
{"key":"dl-00000002","t":$((NOW-8000)),"text":"tidy the wiki index, a draft without steps"}
{"key":"dl-00000003","t":$((NOW-7000)),"text":"Plan: tidy the wiki index, a draft without steps. Steps: 1. x"}
{"key":"dl-00000004","t":$((NOW-6000)),"text":"make the facts line show the queue depth, live draft"}
{"key":"dl-00000005","t":$((NOW-100)),"text":"fresh draft not in the backlog? it is: drafts count"}
J
D=$R/tools/drain-delegate-backlog
out=$("$D" --now $NOW --max 3); echo "$out" | sed 's/^/  /'
echo "$out" | grep -q '^dl-00000001 dead card #11 closed' && ok "closed card -> dead" || no "closed"
echo "$out" | grep -q '^dl-00000002 dead superseded by dl-00000003' && ok "superseded -> dead" || no "superseded"
echo "$out" | grep -q '^dl-00000004 promote' && ok "live -> promote" || no "live"
echo "$out" | tail -1 | grep -q '^drain: dead 2 carded 0 promoted 1 left ' && ok "counts" || no "counts"
dead=$(grep -c '"state": "dead"' "$T/delegate-cards.jsonl")
[ "$dead" = 2 ] && ok "2 dead rows" || no "dead rows: $dead"
L=$("$R/tools/delegate-ledger" --now $NOW)
echo "$L" | grep -q '^dl-00000004 folded by dl-' && ok "draft folded by its spec" || no "fold: $L"
echo "$L" | grep -E '^dl-[0-9a-f]{8} pending [0-9]+ ' | grep -q 'make the facts line' && ok "1 full spec, pending for the filer" || no "spec: $L"
n=$(wc -l < "$T/delegate.jsonl"); "$D" --now $NOW --dry-run >/dev/null
[ "$(wc -l < "$T/delegate.jsonl")" = "$n" ] && ok "dry run writes nothing" || no "dry run"
printf '#!/bin/sh\nexit 1\n' > "$T/cards"; n=$(wc -l < "$T/delegate-cards.jsonl")
"$D" --now $NOW >/dev/null 2>&1 && no "failed read exit 0" || ok "failed board read: exit 1"
[ "$(wc -l < "$T/delegate-cards.jsonl")" = "$n" ] && ok "failed read changes nothing" || no "failed read wrote"
printf '#!/bin/sh\ncat "$STATE_DIR/cards.json"\n' > "$T/cards"
echo '[{"number":20,"title":"dl-00000005: hand refiled.","state":"OPEN"}]' > "$T/cards.json"
"$D" --now $NOW | grep -q '^dl-00000005 carded 20' && ok "open card -> carded" || no "open card"
echo '{"key":"dl-00000006","t":1,"text":"follow up on #30 and #31 when ready ok"}' >> "$T/delegate.jsonl"
echo '[{"number":30,"title":"a","state":"CLOSED"},{"number":31,"title":"b","state":"CLOSED"}]' > "$T/cards.json"
"$D" --now $NOW | grep -q '^dl-00000006 dead cited cards closed' && ok "cited closed -> dead" || no "cited"
printf '{"t":1,"n":3}\n{"t":2,"n":5}\n' > "$T/delegate-backlog.jsonl"
"$R/tools/delegate-ledger" --summary --now $NOW | grep -q 'BACKLOG GROWING 3 -> 5' && ok "facts: growing alarm" || no "alarm"
printf '{"t":1,"n":5}\n{"t":2,"n":3}\n' > "$T/delegate-backlog.jsonl"
"$R/tools/delegate-ledger" --summary --now $NOW | grep -q 'GROWING' && no "alarm when shrinking" || ok "facts: quiet when it drops"
L=$R/modules/clock/user-jobs-fast.d/drain-delegate-backlog
[ -x "$L" ] && bash -n "$L" && sed -n 2p "$L" | grep -q '^# Clock user job (#' && ok "launcher ok" || no "launcher"
grep -q 'tools/drain-delegate-backlog' "$L" && grep -q '"every": 5' "$L.json" && ok "launcher runs the tool every 5 min" || no "launcher content"
exit $fail
