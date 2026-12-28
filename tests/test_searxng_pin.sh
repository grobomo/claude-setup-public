#!/usr/bin/env bash
# #151: the SearXNG image digest in the run script must match the dependency row,
# and the run script must keep its hardening flags and bind to localhost only.
set -euo pipefail
cd "$(dirname "$0")/.."
s=modules/searxng/run-searxng.sh
d=$(grep -o 'sha256:[0-9a-f]\{64\}' "$s" | head -1)
[ -n "$d" ] || { echo "FAIL: no digest pinned in $s"; exit 1; }
grep -q "searxng/searxng@$d" wiki/inventory/dependencies.md || { echo "FAIL: digest not in dependencies.md"; exit 1; }
for f in -- '--read-only' '--cap-drop=ALL' 'no-new-privileges' '127.0.0.1:'; do
  grep -q -e "$f" "$s" || { echo "FAIL: $s lacks $f"; exit 1; }
done
if grep -q 'searxng:latest' "$s"; then echo "FAIL: moving tag"; exit 1; fi
echo "ok test_searxng_pin"
