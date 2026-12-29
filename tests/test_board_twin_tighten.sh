#!/usr/bin/env bash
# Tests #3941: likely_twin needs the shared files to be half of the smaller
# card's file set. One shared hub file out of several is not a twin.
# Usage: bash tests/test_board_twin_tighten.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
python3 -I - "$ROOT/tools/board" <<'PY'
import importlib.machinery, sys
b = importlib.machinery.SourceFileLoader("board", sys.argv[1]).load_module()
def tw(t1, f1, t2, f2):
    return b.likely_twin((t1, "Files: " + f1), (t2, "Files: " + f2))
T1, T2 = "Fix retry log on timeout", "Fix retry log for timeout"
cases = [
 ("true twin, same files", tw(T1, "tools/a, tests/a.sh", T2, "tools/a, tests/a.sh"), True),
 ("true twin, 1 of 2 shared", tw(T1, "tools/a, tests/a.sh", T2, "tools/a, tests/b.sh"), True),
 ("bystander, 1 of 4 shared", tw(T1, "tools/a, tests/a.sh, tools/x, tools/y",
                                 T2, "tools/a, tests/b.sh, tools/z, tools/w"), False),
 ("no shared file", tw(T1, "tools/a", T2, "tools/b"), False),
]
bad = 0
for name, got, want in cases:
    ok = got is want
    bad += not ok
    print(("PASS  " if ok else "FAIL  ") + name)
sys.exit(1 if bad else 0)
PY
