#!/usr/bin/env bash
# Tests #1309: board cache/stamp and gh_limit log trim leave no temp file when the final replace fails.
# Usage: bash tests/test_board_atomic_cache.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/state BOARD_CONFIG=$T/board.env BOARD_SNAPSHOT=$T/snap
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' > "$T/board.env"
R=$ROOT python3 -I - "$T" <<'PY'
import importlib.machinery, importlib.util, os, sys
root = os.environ["R"]; T = sys.argv[1]
sys.path.insert(0, root + "/tools")
ld = importlib.machinery.SourceFileLoader("board", root + "/tools/board")
spec = importlib.util.spec_from_loader("board", ld)
b = importlib.util.module_from_spec(spec); ld.exec_module(b)
import gh_limit
def boom(*a, **k): raise OSError("replace failed")
os.replace = boom
d = T + "/state"; os.makedirs(d, exist_ok=True)
b.SYNC_STAMP = d + "/stamp"
b.SYNC_COALESCE = 5; gh_limit.ENABLED = True
cls = [v for v in vars(b).values() if hasattr(v, "sync_mark")][0]
cls.sync_mark("fp", "line")
big = d + "/log"
open(big, "wb").write(b"x\n" * (gh_limit.MAX_LOG_BYTES))
try: gh_limit._trim(big)
except OSError: pass
left = [f for f in os.listdir(d) if f not in ("stamp", "log")]
print("leftover:", left)
sys.exit(1 if left else 0)
PY
rc=$?
[ $rc -eq 0 ] && echo "PASS no temp left" || echo "FAIL temp left"
exit $rc
