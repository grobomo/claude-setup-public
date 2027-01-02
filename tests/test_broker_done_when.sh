#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #5281: a card asking for a live Reddit broker run gets the note.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T DELEGATE_BOARD=$T/board
export DELEGATE_FIND_ANY=$T/find DELEGATE_CARDS_CMD=$T/cards
fail=0
ok() { echo "ok - $1"; }
no() { echo "FAIL - $1"; fail=1; }
# fake board: keeps each body as $T/body.KEY ($5 = body, $7 = key)
cat > "$T/board" <<'B'
#!/bin/sh
cp "$5" "$STATE_DIR/body.$7"; echo "Queued: #42 $3"
B
printf '#!/bin/sh\nexit 0\n' > "$T/find"
printf '#!/bin/sh\necho "[]"\n' > "$T/cards"
chmod +x "$T/board" "$T/find" "$T/cards"
row() { printf '{"key":"%s","t":1000,"text":"%s"}\n' "$1" "$2" >> "$T/delegate.jsonl"; }
row dl-0000000a "Plan: fix X. Done when: one live run of summarize-reddit-quarantined passes."
row dl-0000000b "Plan: fix Y. Done when: the broker test passes."
"$R/tools/file-delegate-cards" --now 2000 >/dev/null
grep -q "Broker note (#5281" "$T/body.dl-0000000a" && ok "live-run card gets the note" || no "no note: $(cat "$T/body.dl-0000000a")"
grep -q "Broker note" "$T/body.dl-0000000b" && no "plain broker card got the note" || ok "plain broker card has no note"
py() { python3 -I -c "import sys; sys.path.insert(0, '$R/tools'); import broker_done_when as b; print(b.asks_live_run(sys.argv[1]))" "$1"; }
[ "$(py 'Done when: a live Reddit broker run returns a summary')" = True ] && ok "live broker run" || no "live broker run"
[ "$(py 'the broker runs live on the PR head')" = True ] && ok "runs live" || no "runs live"
[ "$(py 'the broker was restarted; run the tests')" = False ] && ok "restart is no live run" || no "restart"
exit $fail
