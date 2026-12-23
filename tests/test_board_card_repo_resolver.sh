#!/bin/bash
# shellcheck disable=SC2016  # checks are eval strings
# #2342 (B9b): per-card gh calls in tools/board use the repo the card
# lives in (board_repo.resolve_bare), not always the worker REPO.
# Fake gh: card 7 exists only in o/mgr. `board block 7` must label it
# there. Unset MANAGER_REPO: o/worker, and no extra lookups.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/sd"
cat >"$T/bin/gh" <<'G'
#!/usr/bin/env python3
import os, sys
a = sys.argv[1:]
open(os.environ["LOG"], "a").write(" ".join(a) + "\n")
if a[:2] == ["issue", "view"] and "--json" in a and a[a.index("--json") + 1] == "number":
    repo = a[a.index("-R") + 1]
    sys.exit(0 if (repo, a[2]) == ("o/mgr", "7") else 1)
G
chmod +x "$T/bin/gh"
cat >"$T/bin/sec" <<'S'
#!/bin/sh
exit 0
S
chmod +x "$T/bin/sec"
export GH=$T/bin/gh LOG=$T/gh.log BOARD_SNAPSHOT=$T/snap BOARD_CARDS_TTL=0
export GH_LIMIT_DIR=$T/gl SECRETARY_DB=$T/none.db STATE_DIR=$T/sd
export REFLECT_ENV=$T/none.env LINK_REPO='' SECRETARY=$T/bin/sec
export BOARD_CONFIG=$T/board.env BOARD_SEEN=$T/seen
: >"$T/snap"
unset REPO MANAGER_REPO
BOARD=${BOARD:-$D/tools/board}
labelled() { grep '^issue edit 7 ' "$LOG" | grep -- '--add-label blocked' | grep -o -- '-R [^ ]*' | head -1; }
go() { : >"$LOG"; "$BOARD" block 7 "waits on #8" >"$T/out" 2>&1; [ -n "${DBG:-}" ] && cat "$T/out"; }

printf "REPO=o/worker\nMANAGER_REPO=o/mgr\nPROJECT=1\n" >"$T/board.env"
go
t "R1 manager card blocked in the manager repo" '[ "$(labelled)" = "-R o/mgr" ]'

printf "REPO=o/worker\nPROJECT=1\n" >"$T/board.env"
go
t "R2 no MANAGER_REPO: worker repo" '[ "$(labelled)" = "-R o/worker" ]'
t "R3 no MANAGER_REPO: no lookup call" '! grep -q -- "--json number" "$LOG"'

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
