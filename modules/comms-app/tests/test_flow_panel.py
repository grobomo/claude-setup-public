#!/usr/bin/env python3
"""test_flow_panel.py: Flow panel on /stats (#936).

flow_html renders the numbers from tools/report-card-flow (flow_data);
flow_cached never blocks, caches 10 min, keeps old numbers when a
refresh fails. Fake cards via FLOW_CARDS_FILE; no network.
Run: python3 -I test_flow_panel.py   Prints PASS/FAIL and "failed N".
"""
import atexit, shutil
import importlib.util, json, os, tempfile, time


def _tmp():
    """A temp folder removed when the test ends (#1020)."""
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    return d


H = os.path.dirname(os.path.abspath(__file__))
T = _tmp()
NOW = 1796860800  # 2026-12-10T00:00:00Z
cards = [
    {"number": 1, "title": "w", "created": "2026-12-09T00:00:00Z", "closed": None,
     "labels": ["worker-ok"], "moves": [["2026-12-09T00:00:00Z", "", "Queued"],
      ["2026-12-09T01:00:00Z", "Queued", "Now"], ["2026-12-09T02:00:00Z", "Now", "Verify"]]},
    {"number": 2, "title": "m", "created": "2026-12-09T00:00:00Z", "closed": None,
     "labels": [], "moves": [["2026-12-09T00:00:00Z", "", "Queued"],
      ["2026-12-09T03:00:00Z", "Queued", "Now"], ["2026-12-09T04:00:00Z", "Now", "Verify"],
      ["2026-12-09T05:00:00Z", "Verify", "Queued"], ["2026-12-09T06:00:00Z", "Queued", "Now"],
      ["2026-12-09T07:00:00Z", "Now", "Verify"]]}]
json.dump(cards, open(T + "/c.json", "w"))
open(T + "/rh.jsonl", "w").write(
    '{"time":1796853600,"workers":{"a":{"state":"busy"},"b":{"state":"no-cards"}}}\n'
    '{"time":1796860200,"workers":{"a":{"state":"busy"},"b":{"state":"busy"}}}\n')
os.environ.update(FLOW_CARDS_FILE=T + "/c.json", ROUTER_HISTORY=T + "/rh.jsonl",
                  STATE_DIR=T)
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


check("empty cache: loading text, no block", "loading" in app.flow_html(None))
app._FLOW.update(t=0.0, d=None, busy=False)
d = app.flow_cached(NOW, wait=True)
check("computed from the tool", d and d["cycle"]["worker"]["n"] == 1 and d["workers"]["busy"] == 70)
h = app.flow_html(d)
check("cycle worker median/p90", "Cycle, worker cards: median 2.0 h, p90 2.0 h" in h)
check("cycle manager", "Cycle, manager cards: median 4.0 h, p90 4.0 h" in h)
check("rework %", "Rework: 50 % (1 of 2 cards)" in h)
check("worker busy / no cards", "Workers: busy 70 %, no cards 30 %" in h)
app._FLOW["t"] = time.time()  # fresh: the page must not start a refresh
check("page carries the panel", 'id="flow"' in app.stats_page() and not app._FLOW["busy"])
app._FLOW["t"] = NOW
# cache: a second call inside 10 min must not recompute
os.environ["FLOW_CARDS_FILE"] = T + "/none.json"
check("cached inside TTL", app.flow_cached(NOW + 599, wait=True) is d)
check("failed refresh after TTL keeps old numbers", app.flow_cached(NOW + 601, wait=True) is d)
check("failure retries in a minute, not 10",
      app._FLOW["t"] == NOW + 601 - app.FLOW_TTL + app.FLOW_RETRY)
os.environ["FLOW_CARDS_FILE"] = T + "/c.json"
d2 = app.flow_cached(NOW + 700, wait=True)
check("recomputed after TTL", d2 is not d and d2["verified"] == 2)
empty = {"days": 7, "cycle": {"worker": {"n": 0, "median": None, "p90": None},
         "manager": {"n": 0, "median": None, "p90": None}}, "rework_pct": None,
         "rework": 0, "verified": 0, "workers": {}}
h = app.flow_html(empty)
check("no data wording", h.count("no data") == 4 and "None" not in h)
# #982: the tool is loaded once, not on every refresh
import importlib.machinery
loads = []
orig = importlib.machinery.SourceFileLoader.exec_module
importlib.machinery.SourceFileLoader.exec_module = lambda self, m: (loads.append(1), orig(self, m))[1]
app._FLOW_MOD = None
m1 = app.flow_compute(NOW)
m2 = app.flow_compute(NOW + 1)
importlib.machinery.SourceFileLoader.exec_module = orig
check("tool loaded once for two refreshes", len(loads) == 1 and app._FLOW_MOD is not None and m1 == m2)
t = time.time()
app._FLOW.update(t=0.0, d=None, busy=False)
os.environ["FLOW_CARDS_FILE"] = T + "/none.json"
app.flow_cached(NOW)
check("default call does not wait", time.time() - t < 1)
# #1276: let that background refresh end before exit; a daemon thread
# writing stderr during interpreter shutdown aborts Python (exit -6)
end = time.time() + 10
while app._FLOW["busy"] and time.time() < end:
    time.sleep(0.05)
check("background refresh ended before exit", not app._FLOW["busy"])
print("failed %d" % fails)
