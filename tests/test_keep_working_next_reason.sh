#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4649: the Stop hook's "QUEUED HAS CARDS" list holds only cards the manager
# may take. Fixture board snapshot; the hook's own functions are called.
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
H=$ROOT/modules/claude/continuous-work/keep-working-on-stop.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }

# what the hook would print for a snapshot: "NEXT <ids>" | "WORK <ids>" | "NONE"
run() {
  STATE_DIR=$T BOARD_CMD=/bin/true python3 -I - "$H" "$T/board-snapshot.txt" <<'PY'
import importlib.util as u, sys, os
s = u.spec_from_file_location("h", sys.argv[1]); h = u.module_from_spec(s); s.loader.exec_module(h)
nxt, wrk, blk = h.split_worker(h.board_next())
nxt, other = h.manager_only(nxt)
ids = lambda ls: " ".join(l.split()[0] for l in ls)
print("NEXT [%s] WORKER [%s]" % (ids(nxt), ids(wrk + other)))
PY
}

# only worker cards in Queued (no manager label, any worker owner or none)
printf '%s\n' '#3673 [Queued] a' '#1950 [Queued] b {claude2}' '#4271 [Queued] c {claude3} {p0-of-9}' '#4337 [Queued] d {worker-ok}' > "$T/board-snapshot.txt"
check "only worker cards: no start-it list" '[ "$(run)" = "NEXT [] WORKER [#4337 #3673 #1950 #4271]" ]'

# a manager card among them is the only one listed
printf '%s\n' '#1 [Queued] w' '#2 [Queued] m {claude} {manager}' '#3 [Queued] x {claude2} {manager}' '#4 [Queued] y {manager} {blocked}' > "$T/board-snapshot.txt"
check "manager card listed; owned and blocked are not" '[ "$(run)" = "NEXT [#2] WORKER [#1 #3]" ]'

# the reason text, with a worker note instead of start-it
check "worker note says watch, not start" 'grep -q "not yours to start" "$H"'
tags() { python3 -I -c 'import sys,importlib.machinery as m,importlib.util as u; l=m.SourceFileLoader("b",sys.argv[1]); s=u.spec_from_loader("b",l); b=u.module_from_spec(s); sys.path.insert(0,sys.argv[2]); l.exec_module(b); print(b.snap_tags({"labels":sys.argv[3:]}))' "$ROOT/tools/board" "$ROOT/tools" "$@"; }
check "board snapshot tags a manager-label card {manager}" '[ "$(tags manager)" = " {manager}" ] && [ "$(tags P1)" = "" ]'
exit $fail
