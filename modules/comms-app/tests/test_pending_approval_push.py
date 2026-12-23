#!/usr/bin/env python3
"""test_pending_approval_push.py: the third push event (#2256, decision 0180).
One push per card entering Pending approval; badge = deadlines + waiting
approvals; opening the app clears it; no other event pushes.
Run: python3 -I test_pending_approval_push.py ; prints PASS/FAIL, "failed N".
"""
import atexit, json, os, shutil, sys, tempfile, time

H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


d = tempfile.mkdtemp()
atexit.register(shutil.rmtree, d, True)
os.environ["STATE_DIR"] = st = os.path.join(d, "st")
os.makedirs(st)
import deadline_push as dp  # noqa: E402

open(os.path.join(st, "vapid-private.pem"), "wb").write(b"fake")
dp.subscribe({"endpoint": "https://push.example/s1", "keys": {"p256dh": "x", "auth": "y"}})
sent = []
rec = lambda sub, msg, pem: sent.append(json.loads(msg)) or 201  # noqa: E731
cards = {5}
ap = lambda: set(cards) if cards is not None else None  # noqa: E731
t = time.time()

check("first run: cards already waiting send nothing", dp.tick(t, rec, ap) == [] and sent == [])
check("no new card: nothing", dp.tick(t + 1, rec, ap) == [] and sent == [])
cards.add(9)
ev = dp.tick(t + 2, rec, ap)
check("a card enters: one approval push", [e["kind"] for e in ev] == ["approval"] and len(sent) == 1)
check("push names the card", sent[0]["title"] == "Needs approval" and "#9" in sent[0]["body"] and sent[0]["card"] == 9)
check("same card again: no second push", dp.tick(t + 3, rec, ap) == [] and len(sent) == 1)
cards.add(11)
cards.add(12)
dp.tick(t + 4, rec, ap)
check("two cards at once: two pushes", len(sent) == 3)
check("badge = approvals waiting", dp.badge_count() == 3 and sent[-1]["count"] == 3)
x = dp.add("+1m", "dl", None, now=t)
dp.tick(t + 100, rec, ap)
check("deadline adds to the badge", dp.badge_count() == 4 and len(sent) == 4)
cards.discard(9)
dp.tick(t + 101, rec, ap)
check("a card leaving drops from the badge, no push", dp.badge_count() == 3 and len(sent) == 4)
cards.add(9)
dp.tick(t + 102, rec, ap)
check("a card re-entering pushes again", len(sent) == 5)
dp.mark_seen()
check("opening the app clears the badge", dp.badge_count() == 0)
n = len(sent)
cards = None
check("board unreadable: no event, no crash", dp.tick(t + 200, rec, ap) == [] and len(sent) == n)
cards = {5, 9, 11, 12}
check("board back, same cards: no push", dp.tick(t + 201, rec, ap) == [] and len(sent) == n)
# no other event pushes: an unrelated state file and card in another status do nothing
open(os.path.join(st, "pain-signals.jsonl"), "w").write('{"kind":"pain"}\n')
check("other signals send none", dp.tick(t + 300, rec, ap) == [] and len(sent) == n)
print(f"failed {fails}")
sys.exit(1 if fails else 0)
