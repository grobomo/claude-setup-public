#!/usr/bin/env bash
# Tests #4109: `board drop N REASON` closes a junk card as not planned
# with REASON as the comment, archives its item, logs one line; refuses
# a card a person filed or commented on, or with an open PR. Fake gh, no network.
# Usage: bash tests/test_board_drop.sh
# shellcheck disable=SC2016,SC2034  # checks are eval'd strings
. "$(dirname "$0")/lib/hermetic-header.sh"
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
B="python3 -I $ROOT/tools/board"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/gl GH=$T/gh BOARD_CONFIG=$T/board.env
export BOARD_SEEN=$T/seen.json BOARD_SNAPSHOT=$T/snap BOARD_CARDS_TTL=0
export SECRETARY_DB=$T/none.db STATE_DIR=$T/sd REFLECT_ENV=$T/none.env
export LINK_REPO='' CALLS=$T/calls VIEW=$T/view.json PRS=$T/prs.json
export MASTER_LOG_CMD=$T/mlog MLOG=$T/mlog.out
mkdir -p "$T/sd"; : > "$T/snap"
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' > "$T/board.env"
printf '#!/bin/sh\necho "$@" >> "$MLOG"\n' > "$T/mlog"; chmod +x "$T/mlog"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }

cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
open(os.environ["CALLS"], "a").write(json.dumps(a) + "\n")
if a[:2] == ["issue", "view"]:
    print(open(os.environ["VIEW"]).read())
elif a[:2] == ["pr", "list"]:
    print(open(os.environ["PRS"]).read())
elif a[:2] == ["api", "graphql"]:
    q = a[a.index("-f") + 1]
    item = {"id": "I7", "updatedAt": "2026-01-01T00:00:00Z", "isArchived": False,
            "project": {"id": "P1", "number": 1, "owner": {"login": "me"},
                        "field": {"id": "F1", "options": [{"id": "oQ", "name": "Queued"}]}},
            "fieldValueByName": {"name": "Queued"}, "agent": None}
    if "projectItems" in q:
        print(json.dumps({"data": {"viewer": {"login": "me"}, "repository": {"issue": {
            "number": 7, "title": "junk", "state": "OPEN", "updatedAt": "x",
            "labels": {"nodes": []}, "projectItems": {"nodes": [item]}}}}}))
    else:
        print(json.dumps({"data": {}}))
else:
    print("")
STUB
chmod +x "$T/gh"

view() { printf '{"state":"OPEN","title":"junk","body":"%s","comments":%s}' "${2:-[L4] junk}" "$1" > "$VIEW"; }
run() { : > "$CALLS"; : > "$MLOG"; out=$($B drop "$@" 2>&1); rc=$?; }
closed() { grep -q '"issue", "close"' "$CALLS"; }

echo '[]' > "$PRS"
view '[{"body":"[L4 router] routed","author":{"login":"bot"}}]'
run 7 "filed by a leaking test (RCA 0040)"
check "1 junk card dropped, exit 0" '[ $rc = 0 ] && echo "$out" | grep -q "dropped #7"'
check "2 closed not planned with the reason" 'grep "\"close\"" "$CALLS" | grep -q "\"not planned\", \"--comment\", \"\[L.*\] Dropped: filed by a leaking test (RCA 0040)\""'
check "3 board item archived" 'grep -q "archiveProjectV2Item" "$CALLS"'
check "4 one log line" '[ "$(wc -l < "$MLOG")" = 1 ] && grep -q "card.dropped 1 7" "$MLOG"'
view '[{"body":"[L4 router] routed"},{"body":"please keep this","author":{"login":"person"}}]'
run 7 "junk"
check "5 person comment: refused, exit 3" '[ $rc = 3 ] && ! closed && echo "$out" | grep -q "comment from a person (person)"'
view '[]'
echo '[{"number":55,"title":"#7 fix","body":"","headRefName":"claude3/7-x"}]' > "$PRS"
run 7 "junk"
check "6 open PR names it: refused" '[ $rc = 3 ] && ! closed && echo "$out" | grep -q "open PR 55"'
echo '[{"number":56,"title":"#70 other","body":"","headRefName":"claude3/70-x"}]' > "$PRS"
run 7 "junk"
check "7 PR for #70 is not #7's" '[ $rc = 0 ] && closed'
echo '[]' > "$PRS"
view '[{"body":"[L4 router] routed"},{"body":"[L4 router] again"}]' '[user1] keep this'
run 7 "junk"
check "10 person filed it: refused, not closed" '[ $rc = 3 ] && ! closed && echo "$out" | grep -q "filed by a person"'
view '[]' '[L4 claude] tagged body'
run 7 "junk"
check "11 TAG_RX body: dropped" '[ $rc = 0 ] && closed'
run 7 ""
check "8 no reason: usage, exit 2" '[ $rc = 2 ] && ! closed'
printf '{"state":"CLOSED","title":"junk","comments":[]}' > "$VIEW"
run 7 "junk"
check "9 closed card: refused" '[ $rc = 3 ] && ! closed'
echo "passed $pass failed $fail"; [ "$fail" = 0 ]
