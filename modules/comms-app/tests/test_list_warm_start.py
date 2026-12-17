#!/usr/bin/env python3
"""test_list_warm_start.py: warm_lists() fills the list cache in the
background at start (#930), so the first request is not cold.
Run: python3 -I test_list_warm_start.py. Prints PASS/FAIL, "failed N".
"""
import importlib.util, os, time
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
    time.sleep(0.3)
    return [{"number": 1, "title": "t"}]


app.open_issues = slow_issues
app.newest_comments = lambda: {}
app.open_asks = lambda a, i: {}
t = time.time()
app.warm_lists()
check("warm_lists returns at once", time.time() - t < 0.2)
time.sleep(0.6)
check("cache filled by the warm read", bool(app.LIST_CACHE) and len(calls) == 1)
t = time.time()
app.github_lists()
check("first request is warm: no wait, no read",
      time.time() - t < 0.1 and len(calls) == 1)
import inspect
check("main() calls warm_caches before serving",
      "warm_caches()" in inspect.getsource(app.main))
print("failed %d" % fails)
raise SystemExit(1 if fails else 0)
