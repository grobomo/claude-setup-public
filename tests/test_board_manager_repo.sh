#!/bin/bash
# shellcheck disable=SC2016  # checks are eval strings
# #1689 (B9a): `board add --manager` files in MANAGER_REPO; unset or
# no flag: the worker repo. Fake gh logs every call.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin"
cat >"$T/bin/gh" <<'G'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
open(os.environ["LOG"], "a").write(" ".join(a) + "\n")
if a[:2] == ["issue", "create"]:
    print("https://example.invalid/o/x/issues/99")
elif a[:2] == ["project", "item-add"]:
    print(json.dumps({"id": "I99"}))
elif a[:2] == ["api", "graphql"]:
    print(json.dumps({"data": {"viewer": {"projectV2": {"id": "P1", "field": {"id": "F1", "options": [
        {"name": n, "id": "o" + n[:2]} for n in ("Now", "Queued", "Done", "Verify")]}}}}}))
elif a[:2] == ["issue", "list"]:
    print("[]")
G
chmod +x "$T/bin/gh"
export GH=$T/bin/gh LOG=$T/gh.log BOARD_SNAPSHOT=$T/snap BOARD_CARDS_TTL=0
export GH_LIMIT_DIR=$T/gl SECRETARY_DB=$T/none.db STATE_DIR=$T/sd REFLECT_ENV=$T/none.env LINK_REPO=
mkdir -p "$T/sd"; : >"$T/snap"
export BOARD_CONFIG=$T/board.env BOARD_SEEN=$T/seen
printf "REPO=o/worker\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n" >"$T/board.env"
unset REPO MANAGER_REPO
BOARD=${BOARD:-$D/tools/board}
go() { : >"$LOG"; "$BOARD" add Queued "T $RANDOM" "b" "$@" >"$T/out" 2>&1; [ -n "${DBG:-}" ] && cat "$T/out"; }
created() { grep '^issue create' "$LOG" | grep -o -- '-R [^ ]*' | head -1; }

go --manager
t "M1 unset: --manager -> worker repo" '[ "$(created)" = "-R o/worker" ]'
t "M10 unset: --manager -> label manager" 'grep "^issue create" "$LOG" | grep -q -- "--label manager"'
t "M11 unset: manager label created" 'grep -q "^label create manager -R o/worker" "$LOG"'
go
t "M12 unset, no flag: no manager label" '! grep "^issue create" "$LOG" | grep -q -- "--label manager"'
t "M2 unset, no flag -> worker repo" '[ "$(created)" = "-R o/worker" ]'
export MANAGER_REPO=o/manager
go --manager
t "M3 set: --manager -> manager repo" '[ "$(created)" = "-R o/manager" ]'
t "M13 set: no manager label" '! grep -q -- "--label manager" "$LOG"'
t "M4 set: no worker-repo issue call" '! grep -q -- "-R o/worker" "$LOG"'
go
t "M5 set, no flag -> worker repo" '[ "$(created)" = "-R o/worker" ]'
export MANAGER_REPO=bad
go --manager
t "M6 bad value -> worker repo" '[ "$(created)" = "-R o/worker" ]'
unset MANAGER_REPO
printf "REPO=o/worker\nMANAGER_REPO=o/fromfile\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n" >"$T/board.env"
go --manager
t "M7 board.env MANAGER_REPO used" '[ "$(created)" = "-R o/fromfile" ]'
printf "REPO=o/worker\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n" >"$T/board.env"
export REPO=o/envrepo
go
t "M8 env REPO wins for lookups" '[ "$(created)" = "-R o/envrepo" ]'
unset REPO
# the allowlist line for board must stay valid (no new, no stale)
t "M9 audit: nothing new or stale for tools/board" '! ROOT=$D bash "$D/tools/check-card-repo-audit" | grep -q "tools/board$\|tools/board "'
echo "$pass passed, $fail failed"
[ $fail = 0 ]
