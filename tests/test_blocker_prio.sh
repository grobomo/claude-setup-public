#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Unit tests for tools/blocker_prio.py (#4927). The router side is in
# tests/lib/route-parts/part-blocker-prio.sh.
D=$(cd "$(dirname "$0")/.." && pwd)
python3 -I - "$D/tools" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import blocker_prio as b
bad = 0
def chk(name, ok):
    global bad
    print(("PASS  " if ok else "FAIL  ") + name); bad += not ok
chk("names PR list", b.named_prs("PRs 4022, 4105, 4071 and 4123 and P0 PR 4073 (#4527)") == [4022, 4071, 4073, 4105, 4123])
chk("bare #N is a card, not a PR", b.named_prs("blocks #4527 and #4789") == [])
chk("no text", b.named_prs(None) == [])
cards = [{"number": 20, "prio": 0, "labels": []}, {"number": 21, "prio": 3, "labels": ["p0-of-9"]}, {"number": 22, "prio": 3, "labels": []}]
prs = {1: (20, 0), 2: (21, 0), 3: (22, 0), 4: (20, 90000), 5: (None, 0)}
chk("stuck: P0 card PRs older than 4 h only", b.stuck_p0_prs(prs, cards, 100000) == {1, 2})
pool = [{"number": 6, "prio": 3}, {"number": 7, "prio": 1}, {"number": 8, "prio": 2}]
t = {6: "PR 1", 7: "PR 1", 8: "PR 3"}.get
chk("boost: prio>1 naming a stuck PR; prio 1 and others left", b.boosted(pool, t, {1}) == {6: [1]})
chk("nothing stuck: no text read", b.boosted(pool, lambda n: 1 / 0, set()) == {})
sys.exit(1 if bad else 0)
PY
