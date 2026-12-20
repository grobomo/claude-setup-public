#!/usr/bin/env bash
# Tests #1554: route-prs reads checks with one `pr view` per open PR,
# never a `pr list` that carries statusCheckRollup (7 s of 11 s), and
# a 2nd call in the same tick reads nothing from gh (cache).
# Usage: bash tests/test_route_prs_one_view_per_pr.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
printf "PUBLIC_REPO=o/p\n" >"$T/board.env"
cat >"$T/gh" <<EOF2
#!/bin/bash
echo "\$*" >>"$T/gh.log"
case "\$1 \$2" in
  "pr list") case "\$*" in *statusCheckRollup*) exit 1;; esac
    echo '[{"number":5,"state":"OPEN","url":"u","headRefName":"claude3/9-x","headRefOid":"a","mergedAt":null,"body":""}]' ;;
  "pr view") echo '{"number":5,"mergeable":"CONFLICTING","statusCheckRollup":[]}' ;;
  *) : ;;
esac
EOF2
chmod +x "$T/gh"
run() { GH=$T/gh BOARD_CONFIG=$T/board.env ROUTE_PRS_CACHE_DIR=$T/c \
  STATE_DIR=$T/s ROUTE_PRS_CACHE_TTL=60 "$ROOT/tools/route-prs" claude3 9; }
a=$(run); n1=$(grep -c "^pr " "$T/gh.log"); b=$(run); n2=$(grep -c "^pr " "$T/gh.log")
f=0
case $a in *'"fix": "conflict"'*) ;; *) echo "FAIL conflict from view: $a"; f=1;; esac
[ "$(grep -c '^pr view 5' "$T/gh.log")" = 1 ] || { echo "FAIL one view"; f=1; }
[ "$a" = "$b" ] && [ "$n1" = "$n2" ] || { echo "FAIL 2nd call not cached"; f=1; }
[ $f = 0 ] && echo "PASS  one view per open PR, 2nd call cached"
exit $f
