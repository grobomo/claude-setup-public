#!/bin/bash
# Tests #1530: the router asks route-prs --batch once for all review
# rows; prs() then answers from it with no further process. A failed
# batch falls back to single calls.
# Usage: bash tests/test_route_prefetch_prs.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
cat >"$T/prs" <<'EOF2'
#!/bin/bash
echo "$*" >>"$LOG"
if [ "$1" = --batch ]; then
  [ -n "${FAILB:-}" ] && exit 1
  while read -r w c; do
    echo "{\"worker\":\"$w\",\"card\":$c,\"prs\":[{\"number\":$c,\"state\":\"OPEN\",\"url\":\"u$c\"}]}"
  done
else echo '[{"number":1,"state":"OPEN","url":"single"}]'; fi
EOF2
chmod +x "$T/prs"
go() { LOG=$T/log FAILB=${1:-} ROUTE_PRS_CMD=$T/prs python3 -I - "$ROOT" <<'PY'
import importlib.machinery, importlib.util, os, sys
p = os.path.join(sys.argv[1], "tools", "route-cards-to-workers")
ld = importlib.machinery.SourceFileLoader("rcw", p)
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("rcw", ld))
ld.exec_module(m)
r = object.__new__(m.Router)
r.prefetch_prs([("claude2", 5), ("claude3", 6)])
print([p["url"] for p in r.prs("claude2", 5)], [p["url"] for p in r.prs("claude3", 6)])
PY
}
: >"$T/log"; a=$(go); n=$(wc -l <"$T/log")
: >"$T/log"; b=$(go 1 | tail -1)
fail=0
[ "$a" = "['u5'] ['u6']" ] && [ "$n" = 1 ] && echo "PASS  one batch call, rows from cache" \
  || { echo "FAIL  got '$a', $n calls"; fail=1; }
[ "$b" = "['single'] ['single']" ] && echo "PASS  batch failure -> single calls" \
  || { echo "FAIL  fallback got '$b'"; fail=1; }
exit $fail
