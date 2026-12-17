#!/usr/bin/env python3
"""test_sched_fold.py: Schedule grid views fold the repeats list (#1009).

Calls sched_grid on sample jobs; the browser test (grid top <= 300, tap
opens, remembered) is calendar_grids in take-screenshots.py.
Run: python3 -I test_sched_fold.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import importlib.util, os, sys, time
H = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(spec)
spec.loader.exec_module(app)
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


def job(n, failed=False):
    return {"job": f"job{n}", "scope": "user", "failed": failed, "secs": 3600,
            "next": time.time() + 600, "last": None, "runs": [], "period": "1 h",
            "result": "", "why": "", "module": ""}


now = time.mktime((2026, 12, 1, 12, 0, 0, 0, 0, -1))
for view in ("week", "month", "year"):
    ok = {"jobs": [job(i) for i in range(8)], "missing": []}
    h = app.sched_grid(ok, view, None, now)
    i, g = h.find('<details id="sjfold"'), h.find("<table class=\"grid")
    check(f"{view}: folded row before the grid", 0 <= i < g)
    check(f"{view}: closed by default, summary counts jobs",
          " open" not in h[i:h.find(">", i)] and "<summary>8 repeating jobs</summary>" in h)
    check(f"{view}: list is inside the fold", h.find('<ul class="sj rep">') > i and h.find("</details>") < g)
    check(f"{view}: no chip when nothing failed", "fchip" not in h)
    bad = {"jobs": [job(0, True)] + [job(i) for i in range(1, 8)], "missing": []}
    h = app.sched_grid(bad, view, None, now)
    check(f"{view}: failed chip with the word on the row",
          '<b class="fchip">1 FAILED</b></summary>' in h)
    none = app.sched_grid({"jobs": [], "missing": []}, view, None, now)
    check(f"{view}: no jobs, no fold", "sjfold" not in none)
check("CSS: chip is danger red", ".jf .fchip{color:var(--danger-fg)}" in src)
check("help.js remembers the fold in localStorage sjopen",
      'jf.open=localStorage.getItem("sjopen")=="1"' in src and 'localStorage.setItem("sjopen"' in src)
print("failed %d" % fails)
sys.exit(1 if fails else 0)
