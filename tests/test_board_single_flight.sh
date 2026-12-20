#!/usr/bin/env bash
# Tests #1603: 5 parallel callers with an expired cards copy -> 1 fetch.
# Also: a lock wait timeout serves the stale copy.
# Usage: bash tests/test_board_single_flight.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/state BOARD_CONFIG=$T/board.env BOARD_SNAPSHOT=$T/snap
export BOARD_CARDS_CACHE=$T/state/cards-v2.json BOARD_CARDS_TTL=30
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' > "$T/board.env"
R=$ROOT python3 -I - "$T" <<'PY'
import importlib.machinery, importlib.util, os, sys, time
root = os.environ["R"]; T = sys.argv[1]
sys.path.insert(0, root + "/tools")
ld = importlib.machinery.SourceFileLoader("board", root + "/tools/board")
spec = importlib.util.spec_from_loader("board", ld)
b = importlib.util.module_from_spec(spec); ld.exec_module(b)
import gh_limit
gh_limit.ENABLED = True; b.CARDS_TTL = 30.0
os.makedirs(T + "/state", exist_ok=True)
log = T + "/fetches"
cls = b.Board
def fake_items(self, rank=False, archived=False):
    open(log, "a").write("x\n"); time.sleep(0.5)
    return [{"content": {"number": 7}, "title": "t", "labels": [], "status": "Todo"}]
cls.items = fake_items
cls.delta_items = lambda self: None
cls.status_field = lambda self: setattr(self, "_status", ("a", "b", "c"))
bad = 0
def callers(n):
    pids = []
    for _ in range(n):
        pid = os.fork()
        if pid == 0:
            try: cls().cached_items()
            except BaseException as e: print("child:", e); os._exit(1)
            os._exit(0)
        pids.append(pid)
    return sum(os.waitpid(p, 0)[1] != 0 for p in pids)
fails = callers(5)
n = len(open(log).read().split())
print("fetches:", n, "child failures:", fails)
bad += (n != 1 or fails)
# lock held elsewhere, copy expired: stale copy, no fetch
os.utime(b.CARDS_CACHE, (1, 1)); os.remove(log)
import fcntl
h = open(b.CARDS_CACHE + ".lock", "a"); fcntl.flock(h, fcntl.LOCK_EX)
b.LOCK_WAIT = 0.3
got = cls().cached_items()
print("stale served:", bool(got), "fetched:", os.path.exists(log))
bad += (not got or os.path.exists(log))
sys.exit(1 if bad else 0)
PY
rc=$?
[ $rc -eq 0 ] && echo "PASS single flight" || echo "FAIL single flight"
exit $rc
