#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4437: browser allow list files exist, the worker list holds only the app
# origin, the decision cites sources, the gsu file has the needed commands.
# R=path: tree to check (default: this repo; a mutated copy in tests).
D=$(cd "$(dirname "$0")/.." && pwd)
R=${R:-$D}
fail=0
ck() { if ! eval "$2"; then echo "FAIL: $1"; fail=1; fi; }
A=$R/modules/browsing/allow-lists
ck "README exists" "test -f $A/README.md"
ck "worker.txt exists" "test -f $A/worker.txt"
for f in "$A"/*.txt; do
  ck "$f: only origin lines" "! grep -vE '^(#.*|[[:space:]]*|https?://[A-Za-z0-9.-]+:[0-9]+)$' $f | grep -q ."
done
n=$(grep -vE '^(#|[[:space:]]*$)' "$A/worker.txt" | tr -d '\r')
ck "worker list is exactly the app origin" "[ \"$n\" = 'http://127.0.0.1:8080' ]"
dec=$(ls "$R"/wiki/decisions/*-browser-url-allow-list-per-role.md 2>/dev/null | head -1)
ck "decision record exists" "test -n '$dec'"
ck "decision cites sources" "grep -q 'Research' '$dec' && grep -q 'skuid' '$dec' && grep -q 'Reddit' '$dec'"
G=$R/modules/browsing/gsu-browser-egress-steps.md
for w in "dnf install" "meta skuid" "systemctl enable" "nft list ruleset" "nft -c"; do
  ck "gsu steps has: $w" "grep -q '$w' $G"
done
[ $fail = 0 ] && echo "ok: browser allow list files"
exit $fail
