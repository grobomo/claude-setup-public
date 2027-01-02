#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #5408: a key whose newest filer row is "retry" (an API limit, or a
# transient failure) is pending with its age, over 60 min it is OVER, and
# the next filer run files it again.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T DELEGATE_BOARD=$T/board DELEGATE_FIND_ANY=$T/find DELEGATE_CARDS_CMD=$T/cards
printf '#!/bin/sh\necho "$3" >> "$STATE_DIR/adds"\necho "Queued: #1 $3"\n' > "$T/board"
printf '#!/bin/sh\nexit 0\n' > "$T/find"
printf '#!/bin/sh\necho "[]"\n' > "$T/cards"
chmod +x "$T/board" "$T/find" "$T/cards"
fail=0; NOW=2000000; H=$((20 * 3600))
row() { printf '{"key":"%s","t":%d,"text":"Plan: %s. Steps: 1. x"}\n' "$1" "$((NOW - H - 600))" "$2" >> "$T/delegate.jsonl"; }
ret() { printf '{"key":"%s","t":%d,"state":"retry","reason":"%s"}\n' "$1" "$((NOW - H))" "$2" >> "$T/delegate-cards.jsonl"; }
row dl-aaaaaaaa limitkey; ret dl-aaaaaaaa "API rate limit already exceeded"
row dl-bbbbbbbb failkey;  ret dl-bbbbbbbb "connection reset"
sum=$("$R/tools/delegate-ledger" --summary --now $NOW)
case "$sum" in *"oldest pending 1210 min"*"OVER 60"*) ;; *) echo "FAIL - summary: $sum"; fail=1;; esac
case "$sum" in *"nothing pending"*) echo "FAIL - retry keys not pending: $sum"; fail=1;; esac
lst=$("$R/tools/delegate-ledger" --now $NOW)
echo "$lst" | grep -q '^dl-aaaaaaaa pending 1210 ' || { echo "FAIL - limit key: $lst"; fail=1; }
echo "$lst" | grep -q '^dl-bbbbbbbb pending retry 1 ' || { echo "FAIL - failed key: $lst"; fail=1; }
"$R/tools/file-delegate-cards" --clock --now $NOW >/dev/null
grep -qx 'limitkey\.' "$T/adds" || { echo "FAIL - limit-retry key not filed"; fail=1; }
grep -qx 'failkey\.' "$T/adds" || { echo "FAIL - failed-retry key not filed"; fail=1; }
[ $fail = 0 ] && echo "ok - retry keys are pending and filed again"
exit $fail
