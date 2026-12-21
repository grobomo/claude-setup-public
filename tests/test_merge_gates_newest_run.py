#!/usr/bin/env python3
"""#1781: route-merge-green-prs ci_state and build-merge-batch
ci_green count only the newest run per check name."""
import importlib.machinery
import importlib.util
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def load(name):
    path = os.path.join(ROOT, "tools", name)
    ld = importlib.machinery.SourceFileLoader(name.replace("-", "_"), path)
    spec = importlib.util.spec_from_loader(ld.name, ld)
    m = importlib.util.module_from_spec(spec)
    ld.exec_module(m)
    return m


def run(at, concl, status="COMPLETED"):
    return {"__typename": "CheckRun", "name": "lint", "status": status,
            "conclusion": concl, "startedAt": at}


OLD, NEW = "2026-12-21T08:10:13Z", "2026-12-21T08:10:21Z"
fails = 0


def t(msg, ok):
    global fails
    print(("ok   " if ok else "FAIL ") + msg)
    fails += not ok


rm = load("route-merge-green-prs")
bb = load("build-merge-batch")
for order in (1, -1):  # list order must not matter
    a = [run(OLD, "FAILURE"), run(NEW, "SUCCESS")][::order]
    b = [run(OLD, "SUCCESS"), run(NEW, "FAILURE")][::order]
    c = [run(OLD, "FAILURE"), run(NEW, "", "IN_PROGRESS")][::order]
    t(f"route ci_state old fail + new ok = green ({order})",
      rm.ci_state({"statusCheckRollup": a}) == "green")
    t(f"route ci_state old ok + new fail = red ({order})",
      rm.ci_state({"statusCheckRollup": b}) == "red")
    t(f"batch ci_green old fail + new ok ({order})", bb.ci_green(a))
    t(f"batch ci_green old ok + new fail ({order})", not bb.ci_green(b))
    t(f"batch ci_green new in progress = not green ({order})",
      not bb.ci_green(c))
# manager #1583: a queued run (no start time yet) is the newest
for at in (None, "0001-01-01T00:00:00Z"):
    for order in (1, -1):
        q = run(at, None, "QUEUED")
        okq = [run(OLD, "SUCCESS"), q][::order]
        badq = [run(OLD, "FAILURE"), q][::order]
        t(f"batch old ok + queued({at}) = not green ({order})",
          not bb.ci_green(okq))
        t(f"route old fail + queued({at}) = not red ({order})",
          rm.ci_state({"statusCheckRollup": badq}) == "green")
st = [{"__typename": "StatusContext", "context": "x", "state": "FAILURE"},
      run(NEW, "SUCCESS")]
t("a failed status context still counts", not bb.ci_green(st)
  and rm.ci_state({"statusCheckRollup": st}) == "red")
print("FAIL" if fails else "PASS")
sys.exit(1 if fails else 0)
