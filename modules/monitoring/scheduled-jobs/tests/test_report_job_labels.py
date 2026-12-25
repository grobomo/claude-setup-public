#!/usr/bin/env python3
"""test_report_job_labels.py (#2853, #2864): report_label gives a
weekly-report run a clear name and a per-job result list, from the
unit's "NAME: start" / "NAME: ok" / "NAME: FAIL exit N" lines.
Run: python3 -I test_report_job_labels.py"""
import importlib.util, json, os, stat, sys, tempfile, shutil, atexit
H = os.path.dirname(os.path.abspath(__file__))
t = tempfile.mkdtemp()
atexit.register(shutil.rmtree, t, True)
fj = os.path.join(t, "journalctl")
U = "weekly-report.service"
def line(at, msg, unit=U):
    return json.dumps({"__REALTIME_TIMESTAMP": str(at * 10**6),
                       "MESSAGE": msg, "_SYSTEMD_USER_UNIT": unit})
L = [line(1005, "claude-usage-report: start"),
     line(1006, "claude-usage-report: ok"),
     line(2005, "claude-usage-report: start"),
     line(2006, "claude-usage-report: FAIL exit 3"),
     line(2007, "major-digest: start"),
     line(3005, "other: first run, stamp only"),
     line(3006, "evil: start", "other.service"),
     "not json"]
open(fj, "w").write("#!/bin/sh\ncat " + os.path.join(t, "j") + "\n")
open(os.path.join(t, "j"), "w").write("\n".join(L) + "\n")
os.chmod(fj, 0o755)
os.environ["JOURNALCTL"] = fj
sp = importlib.util.spec_from_file_location(
    "lsj", os.path.join(H, "..", "list-scheduled-jobs.py"))
m = importlib.util.module_from_spec(sp)
sp.loader.exec_module(m)
import time
r = m.report_label([3000, 1000, 2000], 0, time.time() + 30)
fails = 0
def check(n, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + n)
    fails += not ok
N = "Report jobs (hourly and weekly)"
check("start+ok -> ok, exit 0", r[1000] == (N, [
    {"name": "claude-usage-report", "result": "ok", "exit": 0}]))
check("FAIL exit 3 -> failed, exit 3; start alone -> running; order",
      r[2000] == (N, [
    {"name": "claude-usage-report", "result": "failed", "exit": 3},
    {"name": "major-digest", "result": "running", "exit": None}]))
check("no job (stamp only, other unit, bad json) -> none due, []",
      r[3000] == ("Report jobs (none due)", []))

# history() wiring: only the user-scope weekly-report unit is labelled
m.journal = lambda scope, units, since, dl: ({}, False)
m.runs_of = lambda ev: [{"at": 10, "ok": True}, {"at": 20, "ok": True}]
m.gaps = lambda *a: []
m.report_label = lambda st, since, dl: {t: ("L%d" % t, [t]) for t in st}
jobs = [{"scope": "user", "unit": U, "job": "a"},
        {"scope": "user", "unit": "x.service", "job": "b"},
        {"scope": "system", "unit": U, "job": "c"}]
m.history(jobs, 10**6)
check("report unit, user scope: each run labelled",
      [r.get("label") for r in jobs[0]["history"]] == ["L10", "L20"])
check("report unit: each run gets its jobs list",
      [r.get("jobs") for r in jobs[0]["history"]] == [[10], [20]])
check("other user unit: no label, no jobs",
      all("label" not in r and "jobs" not in r for r in jobs[1]["history"]))
check("same unit name, system scope: no label",
      all("label" not in r for r in jobs[2]["history"]))
def boom(*a):
    raise OSError("no journalctl")
m.report_label = boom
jobs = [{"scope": "user", "unit": U, "job": "a"}]
m.history(jobs, 10**6)
check("label failure keeps history, no label",
      len(jobs[0]["history"]) == 2 and "label" not in jobs[0]["history"][0])
print("failed %d" % fails)
sys.exit(1 if fails else 0)
