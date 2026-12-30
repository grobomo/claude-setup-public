#!/bin/bash
# Tests for a lone "stat" fence in How to test (#4139).
# Run: bash tests/test_grade_worker_pr_stat_fence.sh [GRADER]
. "$(dirname "$0")/lib/hermetic-header.sh"
cd "$(dirname "$0")/.." || exit 1
X=$(readlink -f "${1:-tools/grade-worker-pr}")
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
# own repo with 2 commits, so --fix-stat has a diff to print
R=$D/r; mkdir "$R"
git -C "$R" init -q; echo a > "$R/f"
git -C "$R" add f; git -C "$R" -c user.name=t -c user.email=t@x commit -qm a
echo b >> "$R/f"; git -C "$R" -c user.name=t -c user.email=t@x commit -qam b
fail=0
t() { local n=$1; shift
  if "$@"; then echo "ok - $n"; else echo "FAIL - $n"; fail=1; fi; }
# fix TEXT: run --fix-stat on a body with an empty-ish diff base
fix() { printf '%s\n' "$1" > "$D/b"; (cd "$R" && "$X" --fix-stat "$D/b" HEAD~1) >/dev/null 2>&1; cat "$D/b"; }
BODY=$'## Plan\nx\n\n## How to test\n1. Open it.\nTap ok if it works, problem if not.\n\n```\nstat\n```'
out=$(fix "$BODY")
t "lowercase stat fence: one stat block" test "$(grep -c '^```$' <<<"$out")" = 2
t "no lone stat left" bash -c '! grep -qx "stat" <<<"$1"' _ "$out"
t "block sits above How to test" bash -c '[ "$(grep -n "files\? changed" <<<"$1" | cut -d: -f1)" -lt "$(grep -n "How to test" <<<"$1" | cut -d: -f1)" ]' _ "$out"
out=$(fix $'## How to test\n1. x\n\nStat')
t "bare Stat line removed" bash -c '! grep -qx "Stat" <<<"$1"' _ "$out"
out=$(fix $'## Plan\nx\n\nstat\n\n## How to test\n1. x')
t "placeholder above How to test: one block" test "$(grep -c '^```$' <<<"$out")" = 2
# preflight (stat check) refuses a fence in How to test
python3 -I - "$X" <<'P' || fail=1
import sys, importlib.machinery, importlib.util
l = importlib.machinery.SourceFileLoader("g", sys.argv[1]); sp = importlib.util.spec_from_loader("g", l)
g = importlib.util.module_from_spec(sp); l.exec_module(g)
bad = "## How to test\n1. x\n```\nstat\n```\n"
ok = "## How to test\n1. x\n\n## Other\n```\nx\n```\n"
r = [bool(g.stat_problem(bad, [])), not g.stat_problem(ok, [])]
for n, v in zip(("fence in How to test refused", "fence in later section ok"), r):
    print(("ok - " if v else "FAIL - ") + n)
sys.exit(0 if all(r) else 1)
P
exit $fail
