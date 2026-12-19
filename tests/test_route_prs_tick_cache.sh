#!/usr/bin/env bash
# Tests #1350: the router keeps route-prs' `gh pr list` cache valid for
# the whole tick (a tick runs minutes; the 20 s TTL missed on most asks).
# Usage: bash tests/test_route_prs_tick_cache.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
printf '#!/bin/bash\necho "${ROUTE_PRS_CACHE_TTL:-unset}" >>"%s/ttl"\necho "[]"\n' \
  "$T" >"$T/prs"
chmod +x "$T/prs"
out=$(ROUTE_PRS_CMD=$T/prs python3 -I - "$ROOT" "$T" <<'PY' 2>&1
import importlib.machinery, importlib.util, os, sys, time
root, t = sys.argv[1], sys.argv[2]
p = os.path.join(root, "tools", "route-cards-to-workers")
ld = importlib.machinery.SourceFileLoader("rcw", p)
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("rcw", ld))
ld.exec_module(m)
ask = lambda: m.Router.prs(object(), "claude2", 5)
ask()                                  # no tick yet: route-prs default
m.TICK_T0[0] = time.time() - 300       # 5 min into a tick
ask()
os.environ["ROUTE_PRS_CACHE_TTL"] = "0"  # explicit setting wins
ask()
print(open(os.path.join(t, "ttl")).read().split())
PY
)
want="['unset', '320', '0']"
if [ "$out" = "$want" ]; then echo "PASS  tick-long cache TTL: $out"; exit 0; fi
echo "FAIL  want $want, got: $out"; exit 1
