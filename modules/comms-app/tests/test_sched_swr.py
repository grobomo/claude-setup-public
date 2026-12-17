#!/usr/bin/env python3
"""test_sched_swr.py: schedule_data is stale-while-revalidate (#1122).
Run: python3 -I test_sched_swr.py
"""
import atexit, shutil
import importlib.util, os, sys, tempfile, threading, time

H = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


d = tempfile.mkdtemp()
atexit.register(shutil.rmtree, d, True)
fake = os.path.join(d, "fake.py")
cnt = os.path.join(d, "runs")
open(fake, "w").write(
    "import time, sys\nopen(%r, 'a').write('x')\ntime.sleep(5)\nprint('{\"jobs\": []}')\n" % cnt)
app.SCHED = fake
app.SCHED_TTL = 1

# first call does not wait (#1130): warming, one background run
t = time.time()
r = app.schedule_data()
check("first call returns at once, warming", time.time() - t < 0.5 and r.get("warming") is True)
time.sleep(5.5)
check("one run so far, copy filled", len(open(cnt).read()) == 1 and app._SCHED)

# (a) after the TTL: instant, old copy
time.sleep(1.2)
t = time.time()
r = app.schedule_data()
dt = time.time() - t
check("(a) call after TTL returns in <0.5 s (%.2f)" % dt, dt < 0.5 and r == {"jobs": []})

# (b) many calls while a refresh runs: still one run
ths = [threading.Thread(target=app.schedule_data) for _ in range(5)]
[x.start() for x in ths]
[x.join() for x in ths]
time.sleep(0.3)
check("(b) one refresh at a time (2 runs total)", len(open(cnt).read()) == 2)
time.sleep(5.2)
check("refresh finished, busy flag cleared", not app._SCHED_BUSY)

# (c) queued_not_worker_ok with an empty cache: no fetch
app.LIST_CACHE = {}
called = []
app._fetch_lists = lambda: called.append(1)
app.board = lambda full=False, raw=False: {}
check("(c) empty cache: 0 and no _fetch_lists", app.queued_not_worker_ok() == 0 and not called)
sys.exit(1 if fails else 0)
