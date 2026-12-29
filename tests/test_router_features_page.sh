#!/usr/bin/env bash
# Router feature page check (#3991): every tools/route-* file must have
# its own bullet line ("- tools/route-X") in wiki/reference/router-features.md, and the page's rows
# must each carry Source, Why and Dispatcher lines. Also lists the
# open gap rows (info). Exit 1 if a file is missing or a row is
# malformed. Usage: bash tests/test_router_features_page.sh
# Env: PAGE and ROUTE_DIR override the defaults (used by the test).
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
PAGE=${PAGE:-$ROOT/wiki/reference/router-features.md}
ROUTE_DIR=${ROUTE_DIR:-$ROOT/tools}
bad=0
[ -f "$PAGE" ] || { echo "FAIL: no page $PAGE"; exit 1; }
n=0
for f in "$ROUTE_DIR"/route-*; do
  [ -f "$f" ] || continue
  n=$((n + 1))
  b=tools/$(basename "$f")
  if ! grep -q -x -F -- "- $b" "$PAGE"; then
    echo "FAIL: $b is not on the page"
    bad=1
  fi
done
[ "$n" -gt 0 ] || { echo "FAIL: no route-* files in $ROUTE_DIR"; bad=1; }
rows=$(grep -c '^### ' "$PAGE")
for k in Source Why Dispatcher; do
  c=$(grep -c "^- $k: " "$PAGE")
  if [ "$c" -ne "$rows" ]; then
    echo "FAIL: $rows rows but $c '- $k:' lines"
    bad=1
  fi
done
echo "files: $n, rows: $rows"
echo "open gaps:"
grep -E '^- Dispatcher: .*gap [A-Z]' "$PAGE" | grep -o 'gap [A-Z0-9-]*' | sort -u | sed 's/^/  /'
if [ "$bad" = 0 ]; then echo "OK"; else exit 1; fi
