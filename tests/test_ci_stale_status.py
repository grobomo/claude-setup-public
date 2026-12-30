#!/usr/bin/env python3
"""#4310: a check stuck in_progress with a conclusion set counts as
done (tools/ci_state.py done()), and a check pending past the limit
gets one rerun per head in tools/route-prs, then turns red.
Run: python3 -I tests/test_ci_stale_status.py"""
import atexit, json, os, shutil, subprocess, sys, tempfile
D = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(D, "tools"))
import ci_state  # noqa: E402

FAILS = []


def chk(name, ok):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        FAILS.append(name)


# PR 3777: job status in_progress, conclusion success, completedAt set
STALE = {"__typename": "CheckRun", "name": "tests", "status": "IN_PROGRESS",
         "conclusion": "SUCCESS", "startedAt": "2026-12-29T03:45:00Z",
         "completedAt": "2026-12-29T03:47:42Z"}
chk("done: in_progress + success", ci_state.done(STALE))
chk("done: in_progress, no conclusion is not done",
    not ci_state.done(dict(STALE, conclusion="")))
chk("done: completed", ci_state.done({"status": "COMPLETED"}))
older = dict(STALE, status="COMPLETED", conclusion="FAILURE",
             startedAt="2026-12-29T03:00:00Z")
kept = ci_state.newest_runs([older, STALE])
chk("rank: stale-status success beats older failure",
    kept == [STALE])
newer = dict(older, startedAt="2026-12-29T04:00:00Z")
chk("rank: a newer failed run beats the stale-status one",
    ci_state.newest_runs([STALE, newer]) == [newer])
queued = {"__typename": "CheckRun", "name": "tests", "status": "QUEUED"}
chk("rank: a queued run beats a finished one",
    ci_state.newest_runs([queued, older]) == [queued])
chk("age: queued 0001 is None",
    ci_state.age_s({"startedAt": "0001-01-01T00:00:00Z"}, 0) is None)

GH = r'''#!/bin/bash
case $1 in
  run) echo "$3" >>"$T_LOG"; exit 0 ;;
  pr) ;; *) exit 0 ;;
esac
view=0; [ "$2" = view ] && view=1
python3 -I - "$view" <<'PY'
import json, os, sys
row = {"number": 5, "state": "OPEN", "url": "u",
  "mergeable": "MERGEABLE", "headRefName": "claude3/9-x",
  "headRefOid": "abcdef1234567890", "mergedAt": None, "body": "",
  "statusCheckRollup": json.loads(os.environ["CHK"])}
print(json.dumps(row if sys.argv[1] == "1" else [row]))
PY
'''
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
with open(os.path.join(T, "board.env"), "w") as f:
    f.write("REPO=o/r\nPUBLIC_REPO=o/p\n")
with open(os.path.join(T, "gh"), "w") as f:
    f.write(GH)
os.chmod(os.path.join(T, "gh"), 0o755)
LOG = os.path.join(T, "log")


def run(chk_rows):
    env = dict(os.environ, CHK=json.dumps(chk_rows), T_LOG=LOG,
               GH=os.path.join(T, "gh"), BOARD_CONFIG=os.path.join(T, "board.env"),
               STATE_DIR=os.path.join(T, "st"), ROUTE_OWNER="me",
               ROUTE_PRS_CACHE_TTL="0", ROUTE_PRS_STUCK_MIN="40",
               PATH=T + ":" + os.environ["PATH"])
    r = subprocess.run([os.path.join(D, "tools", "route-prs"), "claude3", "9"],
                       env=env, capture_output=True, text=True, timeout=60)
    return json.loads(r.stdout)[0]


def reruns():
    return open(LOG).read().split() if os.path.exists(LOG) else []


o = run([STALE])
chk("route-prs: in_progress + success not pending", o["pending"] is False)
chk("route-prs: in_progress + success no fix", o["fix"] == "")
chk("route-prs: no rerun for a done check", reruns() == [])

STUCK = {"__typename": "CheckRun", "name": "tests", "status": "IN_PROGRESS",
         "conclusion": "", "startedAt": "2026-01-01T00:00:00Z",
         "detailsUrl": "https://x/actions/runs/777/job/1"}
o = run([STUCK])
chk("stuck: first tick pending", o["pending"] is True)
chk("stuck: first tick no fix", o["fix"] == "")
chk("stuck: one rerun of run 777", reruns() == ["777"])
chk("stuck: reason names check and age",
    o["pending_why"].startswith("tests ") and o["pending_why"].endswith("m"))
o = run([STUCK])
chk("stuck again: no second rerun", reruns() == ["777"])
chk("stuck again: red", o["fix"] == "ci: stuck pending: tests")
chk("stuck again: not pending", o["pending"] is False)

import time  # noqa: E402
fresh = dict(STUCK, startedAt=time.strftime("%Y-%m-%dT%H:%M:%SZ",
                                            time.gmtime(time.time() - 300)))
os.remove(LOG)
o = run([fresh])
chk("young pending: pending, no rerun", o["pending"] and reruns() == [])
chk("young pending: reason 'tests 5m'", o["pending_why"] == "tests 5m")

subprocess.run(["rm", "-rf", T])
sys.exit(1 if FAILS else 0)
