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
import os, tempfile, time
td = tempfile.mkdtemp(); cp = os.path.join(td, "c.json")
big = [{"number": n, "prio": 3, "updated": "u1"} for n in range(1, 401)]
calls = []
def rd(n):
    calls.append(n); time.sleep(0.01); return "PR %d" % (n % 7)
t0 = time.time(); tx, r1, s1 = b.cached_texts(big, rd, cp); dt1 = time.time() - t0
chk("400 cards, first tick: at most 20 reads, 380 left", (r1, s1, len(calls)) == (20, 380, 20))
chk("read card text kept as PR list", tx(3) == "PR 3" and tx(399) is None)
for _ in range(19): b.cached_texts(big, rd, cp)
calls.clear(); t0 = time.time(); tx, r2, s2 = b.cached_texts(big, rd, cp); dt2 = time.time() - t0
chk("400 cards, all cached: 0 reads, under 1 s", (r2, s2, calls) == (0, 0, []) and dt2 < 1)
big[4]["updated"] = "u2"
tx, r3, _ = b.cached_texts(big, rd, cp)
chk("an updated card is read again, only it", (r3, calls) == (1, [5]))
chk("boost on cached texts", 3 in b.boosted(big, tx, {3}))
open(cp, "w").write("junk")
chk("bad cache file: read again, no crash", b.cached_texts(big[:2], rd, cp)[1] == 2)
# #5253: the real pool shape is tools/board card_row (cards-json): an
# issue edit moves "iu" even when the project item "updated" stays.
from importlib.machinery import SourceFileLoader
import importlib.util as iu_
ld = SourceFileLoader("board_mod", os.path.join(sys.argv[1], "board"))
bm = iu_.module_from_spec(iu_.spec_from_loader("board_mod", ld)); ld.exec_module(bm)
item = {"content": {"number": 9}, "status": "Queued", "state": "OPEN", "labels": ["worker-ok"],
        "updated": "2027-01-01T00:00:00Z", "iu": "2027-01-01T01:00:00Z", "title": "t"}
row = bm.card_row(item)
chk("card_row has updated and iu", row["updated"] and row["iu"] == item["iu"])
calls.clear(); os.remove(cp)
b.cached_texts([row], rd, cp); b.cached_texts([row], rd, cp)
chk("real shape: read once, then cached", calls == [9])
row["iu"] = "2027-01-02T00:00:00Z"; b.cached_texts([row], rd, cp)
chk("issue edit (iu) reads again", calls == [9, 9])
calls.clear(); nk = [{"number": 9, "prio": 3}]
b.cached_texts(nk, rd, cp); b.cached_texts(nk, rd, cp)
chk("no updated/iu: never cached (read each tick)", calls == [9, 9])
import shutil; shutil.rmtree(td)
sys.exit(1 if bad else 0)
PY
