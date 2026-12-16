#!/usr/bin/env bash
# Tests #802: `board archive-done` archives old closed Done cards;
# the default read skips archived cards; move/adopt look in the
# archive. Fake gh (python), no network.
# Usage: bash tests/test_board_archive_done.sh
# shellcheck disable=SC2016,SC2034  # vars are read inside eval
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/state GH=$T/gh BOARD_CONFIG=$T/board.env
export BOARD_SEEN=$T/seen.json BOARD_SNAPSHOT=$T/snap BOARD_CARDS_TTL=0
export SECRETARY_DB=$T/none.db STATE_DIR=$T/sd
mkdir -p "$T/sd"
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' > "$T/board.env"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }

# Fake gh. Cards: 1 Done closed old, 2 Done closed new, 3 Done OPEN old,
# 4 Verify closed old, 5 Done closed old (archive of it FAILS),
# 6 Done closed old and already archived. archived ids live in $T/arch.
cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, re, sys
T = os.path.dirname(os.path.abspath(__file__))
a = sys.argv[1:]
arch = set(open(T + "/arch").read().split()) if os.path.exists(T + "/arch") else {"I6"}
def log(s):
    open(T + "/calls", "a").write(s + "\n")
def card(n, st, state, upd):
    return {"id": "I%d" % n, "updatedAt": upd, "isArchived": "I%d" % n in arch,
            "fieldValueByName": {"name": st},
            "content": {"number": n, "title": "t%d" % n, "state": state}}
OLD, NEW = "2020-01-01T00:00:00Z", "2999-01-01T00:00:00Z"
ALL = [card(1, "Done", "CLOSED", OLD), card(2, "Done", "CLOSED", NEW),
       card(3, "Done", "OPEN", OLD), card(4, "Verify", "CLOSED", OLD),
       card(5, "Done", "CLOSED", OLD), card(6, "Done", "CLOSED", OLD)]
if a[:2] == ["api", "graphql"]:
    q = a[a.index("-f") + 1]
    m = re.search(r"mutation.*?(archive|unarchive)ProjectV2Item", q)
    if m:
        i = [x for x in a if x.startswith("i=")][0][2:]
        log(m.group(1) + " " + i)
        if i == "I5" and m.group(1) == "archive":
            sys.stderr.write("boom\n"); sys.exit(1)
        arch = arch | {i} if m.group(1) == "archive" else arch - {i}
        open(T + "/arch", "w").write(" ".join(arch))
        print(json.dumps({"data": {}})); sys.exit(0)
    if 'field(name:"Status")' in q:
        p = {"id": "P", "field": {"id": "F", "options": [
            {"id": "o%d" % k, "name": n} for k, n in enumerate(["Queued", "Now", "Verify", "Done"])]}}
    else:
        both = "archivedStates:[ARCHIVED,NOT_ARCHIVED]" in q
        log("items " + ("all" if both else "default"))
        nodes = [c for c in ALL if both or not c["isArchived"]]
        if "isArchived" not in q:
            nodes = [{k: v for k, v in c.items() if k != "isArchived"} for c in nodes]
        p = {"items": {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": nodes}}
    print(json.dumps({"data": {"viewer": {"projectV2": p}}}))
elif a[:2] == ["project", "item-edit"]:
    log("edit " + a[a.index("--id") + 1])
else:
    log("other " + " ".join(a[:2]))
STUB
chmod +x "$T/gh"
B="python3 -I $ROOT/tools/board"
calls() { cat "$T/calls" 2>/dev/null; }

out=$($B archive-done --dry-run 2>&1)
check "A1 dry-run lists #1 and #5, prints count, calls no mutation" 'echo "$out" | grep -q "^#1 would archive" && echo "$out" | grep -q "^#5 would archive" && echo "$out" | grep -qx "would archive 2 Done cards older than 2 days" && ! calls | grep -q "archive "'
check "A2 not listed: new (#2), open (#3), Verify (#4), already archived (#6)" '! echo "$out" | grep -qE "^#[2346] "'

out=$($B archive-done 2>&1); rc=$?
check "A3 real run archives #1, tries #5 (fails: exit 1, count 1, #5 named)" '[ $rc = 1 ] && calls | grep -qx "archive I1" && calls | grep -qx "archive I5" && echo "$out" | grep -q "#5: archive failed" && echo "$out" | grep -q "archived 1 Done cards older than 2 days (1 failed)"'
check "A4 never archives #2 #3 #4 #6" '! calls | grep -qE "archive I[2346]$"'

out=$($B archive-done --days 99999 2>&1)
check "A5 --days 99999: nothing is that old, 0 archived" 'echo "$out" | grep -q "archived 0 Done cards older than 99999 days"'
out=$($B archive-done --bogus 2>&1); rc=$?
check "A6 bad argument: usage, exit 2" '[ $rc = 2 ] && echo "$out" | grep -q usage'

# default read skips archived; archive reads ask for both states
: > "$T/calls"; out=$($B cards-json)
check "A7 cards-json: default read, no archived cards (#1 gone)" 'calls | grep -qx "items default" && ! calls | grep -q "items all" && ! echo "$out" | grep -q "\"number\": 1,"'

# move / adopt find an archived card
: > "$T/calls"; out=$($B adopt 1 2>&1)
check "A8 adopt of an archived card: already on the board, not restored" 'echo "$out" | grep -qx "#1 already on the board" && ! calls | grep -q "unarchive"'
: > "$T/calls"; out=$($B move 1 Queued 2>&1)
check "A9 move of an archived card restores it first, then sets status" 'calls | grep -qx "unarchive I1" && calls | grep -qx "edit I1" && echo "$out" | grep -q "#1 -> Queued"'
: > "$T/calls"; out=$($B move 2 Verify 2>&1)
check "A10 move of a visible card does not read the archive" '! calls | grep -q "items all"'
out=$($B move 99 Queued 2>&1); rc=$?
check "A11 unknown card: not on the board (after looking in the archive)" '[ $rc != 0 ] && echo "$out" | grep -q "#99 is not on the board"'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
