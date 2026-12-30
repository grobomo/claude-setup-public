"""#3509: the router's tick rows carry "startable": the cards at least
one worker may start this tick (P0 cards only in a P0, the assign card
for an assigned worker), next to queued_ok."""
import atexit, importlib.machinery, importlib.util, json, os, shutil, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
tmp = tempfile.mkdtemp()
atexit.register(shutil.rmtree, tmp, True)
os.environ["XDG_STATE_HOME"] = tmp
SRC = os.environ.get("S", os.path.join(HERE, "..", "tools", "route-cards-to-workers"))
loader = importlib.machinery.SourceFileLoader("rc", SRC)
spec = importlib.util.spec_from_loader("rc", loader)
rc = importlib.util.module_from_spec(spec)
loader.exec_module(rc)
fails = 0


def chk(name, ok):
    global fails
    print(("ok   " if ok else "FAIL ") + name)
    fails += 0 if ok else 1


cards = [{"number": n, "labels": []} for n in range(100, 179)]
cards.append({"number": 50, "labels": []})                 # the P0 card
cards.append({"number": 51, "labels": ["p0-of-50"]})       # its sub-card
cards.append({"number": 60, "labels": ["assign-of-60"]})      # an assign card
nums = [x["number"] for x in cards]
W = ["claude4", "claude5", "claude6"]
p0 = {"card": 50}

chk("T1 no P0, no pin: every routable card",
    rc.startable_count(cards, nums, W, None, {}) == len(nums))
chk("T2 P0: only the P0 card and its p0-of-N (not 79 queued)",
    rc.startable_count(cards, [n for n in nums if n not in (50, 51)], W, p0, {}) == 0
    and rc.startable_count(cards, nums, W, p0, {}) == 2)
chk("T3 assigned worker: its assign card counts",
    rc.startable_count(cards, [60], ["claude6"], None, {"claude6": 60}) == 1)
chk("T4 assign card with its worker absent: nobody may start it",
    rc.startable_count(cards, [60], ["claude4"], None, {"claude6": 60}) == 0)
chk("T5 assigned worker with no assign card in the pool: 0",
    rc.startable_count(cards, [100, 101], ["claude6"], None, {"claude6": 60}) == 0)

p = os.path.join(tmp, "ticks.jsonl")
rc.log_ticks(p, {"claude4": {"state": "p0-standby"}}, [1, 2, 3], 1000, 0)
rc.log_ticks(p, {"claude4": {"state": "idle"}}, [1], 1001)
rows = [json.loads(ln) for ln in open(p)]
chk("T6 tick row has startable 0 and keeps queued_ok 3",
    rows[0].get("startable") == 0 and rows[0]["queued_ok"] == 3)
chk("T7 no count given: no startable key (alarm falls back)", "startable" not in rows[1])
print("PASS" if not fails else f"{fails} FAILED")
sys.exit(1 if fails else 0)
