#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4633: a delegate text naming a P0 card, with no p0-support: tag, is
# fed in the supply band (decision 0326). Stubs only.
# Run: bash tests/test_delegate_p0_band.sh
cd "$(dirname "$0")/.." || exit 1
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
export STATE_DIR=$D
fail=0
tools/delegate "Plan: tidy a wiki page" >/dev/null
tools/delegate "Plan: finish PR 4045 of p0-of-4519 card" >/dev/null
tools/delegate "Plan: more tidy of a page" >/dev/null
tools/delegate "Plan: P0 of #1728 queue change" >/dev/null
python3 -I - "$D" <<'P' > "$D/out"
import sys, json
from importlib.machinery import SourceFileLoader
m = SourceFileLoader("c", "modules/runner/collect-planner-feeds").load_module()
m.built_keys = lambda: set()
m.posted_keys = lambda: {}
for r in m.src_delegate(sys.argv[1]):
    print(r["fact"])
P
t() { if "$@"; then echo "ok - $1"; else echo "FAIL - $*"; fail=1; fi; }
t [ "$(sed -n 1p "$D/out")" = "Plan: finish PR 4045 of p0-of-4519 card" ]
t [ "$(sed -n 2p "$D/out")" = "Plan: P0 of #1728 queue change" ]
t [ "$(sed -n 3p "$D/out")" = "Plan: tidy a wiki page" ]
t [ "$(sed -n 4p "$D/out")" = "Plan: more tidy of a page" ]
exit $fail
