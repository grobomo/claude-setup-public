#!/usr/bin/env python3
"""test_list_stale_refresh.py: a list older than LIST_TTL is served at
once and rebuilt once in the background (#920). Stub GitHub reads
that take 0.5 s. Run: python3 -I test_list_stale_refresh.py
Prints PASS/FAIL and "failed N".
"""
import importlib.util, os, time, threading
H = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0
calls = []


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


def slow_issues():
    calls.append(1)
    time.sleep(0.5)
    return [{"number": 1, "title": "t"}] * len(calls)


app.open_issues = slow_issues
app.newest_comments = lambda: {}
app.open_asks = lambda a, i: {}

t = time.time()
app.github_lists()
check("cold cache waits for the read", time.time() - t >= 0.5 and len(calls) == 1)
t = time.time()
app.github_lists()
check("inside the TTL: no new read", time.time() - t < 0.1 and len(calls) == 1)
# #1625: the page polls every 20 s; that must not start a GitHub read
check("TTL is above the 20 s page poll", app.LIST_TTL > 20)
app.LIST_CACHE["t"] -= 20
app.github_lists()
time.sleep(0.2)
check("a 20 s old copy is not refreshed", len(calls) == 1)
app.LIST_CACHE["t"] += 20
app.LIST_CACHE["t"] -= app.LIST_TTL + 1
t = time.time()
_, iss = app.github_lists()
check("stale copy returned at once", time.time() - t < 0.2 and len(iss) == 1)
for _ in range(5):  # a burst of loads while the refresh runs
    app.github_lists()
time.sleep(0.8)
check("burst caused one refresh", len(calls) == 2)
check("refresh replaced the copy", len(app.github_lists()[1]) == 2)
# #1506: a copy hours old (no page open for a while) is served at
# once too; waiting for the read made the board empty for 35-45 s.
app.LIST_CACHE["t"] -= 3 * 3600
t = time.time()
_, iss = app.github_lists()
check("very old copy returned at once", time.time() - t < 0.2 and len(iss) == 2)
time.sleep(0.8)
check("very old copy refreshed in background", len(calls) == 3)
t = time.time()
app.github_lists(fresh=True)
check("fresh=1 waits", time.time() - t >= 0.5 and len(calls) == 4)


def boom():
    raise RuntimeError("gh down")


app.open_issues = boom
app.LIST_CACHE["t"] -= app.LIST_TTL + 1
old = app.LIST_CACHE["issues"]
_, iss = app.github_lists()
time.sleep(0.2)
check("failed refresh keeps the old copy", iss is old and app.LIST_CACHE["issues"] is old and not app.LIST_BUSY)


class SlowUpdate(dict):  # widens the gap a clear()+update() swap leaves
    def update(self, *a, **k):
        time.sleep(0.3)
        super().update(*a, **k)


# #928: a reader during a refresh never sees an empty cache
app.open_issues = lambda: [{"number": 9}]
app.LIST_CACHE = SlowUpdate(app.LIST_CACHE)
seen, stop = [], []


def reader():
    while not stop:
        seen.append(len(app.LIST_CACHE.copy()))
        time.sleep(0.005)


rt = threading.Thread(target=reader)
rt.start()
app._fetch_lists()
stop.append(1)
rt.join()
check("reader during swap never sees empty", seen and min(seen) > 0)
check("swap installed the new copy", app.LIST_CACHE["issues"] == [{"number": 9}])
print(f"failed {fails}")
raise SystemExit(1 if fails else 0)
