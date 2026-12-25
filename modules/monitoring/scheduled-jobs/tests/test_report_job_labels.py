#!/usr/bin/env python3
"""test_report_job_labels.py (#2853): report_label names the jobs a
weekly-report run started, from the unit's "NAME: start" lines.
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
     line(2006, "major-digest: start"),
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
check("one job", r[1000] == "report jobs: claude-usage-report")
check("two jobs, in order", r[2000] == "report jobs: claude-usage-report, major-digest")
check("no job (stamp only, other unit, bad json)", r[3000] == "report jobs (none due)")
print("failed %d" % fails)
sys.exit(1 if fails else 0)
