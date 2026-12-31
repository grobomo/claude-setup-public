"""dl-b9fbc9f2 (#4379): RETIRED-KEY counts only keys still out of supply.
Hermetic: temp state dir, echo/printf stand in for gh and git."""
import importlib.machinery
import importlib.util
import json
import os
import shutil
import sys
import tempfile

D = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(D, "tools"))
ldr = importlib.machinery.SourceFileLoader("wa", os.path.join(D, "tools", "worker-alarm"))
spec = importlib.util.spec_from_loader("wa", ldr)
wa = importlib.util.module_from_spec(spec)
ldr.exec_module(wa)

NOW = 1000000
KEYS = {"stuck": "dl-00000001", "carded": "dl-00000002",
        "built": "dl-00000003", "main": "dl-00000004",
        "reset": "dl-00000005"}
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


def run(titles="", log="", built=True, reset=True, carded=()):
    t = tempfile.mkdtemp()
    with open(t + "/p0-step-claims.jsonl.retired", "w") as f:
        for k in KEYS.values():
            f.write(json.dumps({"key": k, "t": NOW - 60, "priority": ""}) + "\n")
    counts = {k: 2 for k in KEYS.values()}
    if reset:
        counts[KEYS["reset"]] = 0
    with open(t + "/p0-step-claims.jsonl.counts", "w") as f:
        json.dump(counts, f)
    if built:
        with open(t + "/built-keys.txt", "w") as f:
            f.write(KEYS["built"] + " title|why|main\n")
    if carded:  # #4514: keys a card body names (written by the filer)
        json.dump({k: 1 for k in carded},
                  open(t + "/p0-step-claims.jsonl.carded", "w"))
    open(t + "/titles", "w").write(titles)
    open(t + "/log", "w").write(log)
    os.environ.update(PLANNER_STATE_DIR=t,
                      ALARM_RETIRED_TITLES_CMD="cat " + t + "/titles",
                      ALARM_RETIRED_MAINLOG_CMD="cat " + t + "/log")
    r = wa.retired_keys(NOW)
    shutil.rmtree(t)
    return r.get("flow:retiredkey", (0, ""))[1]


out = run(titles="#1 build %s thing\n" % KEYS["carded"],
          log="#2 Fix %s\n" % KEYS["main"])
check("only the stuck key counted: " + out,
      "RETIRED-KEY: 1 delegate keys" in out and KEYS["stuck"] in out)
for n in ("carded", "built", "main", "reset"):
    check(n + " key not counted", KEYS[n] not in out)
out = run(built=False)
check("without built-keys.txt the built key counts again",
      "RETIRED-KEY: 4 " in out and KEYS["built"] in out)
out = run(titles="", log="", built=True)
check("no card, no main: stuck + carded + main count (3)",
      "RETIRED-KEY: 3 " in out)
out = run(carded=[KEYS["stuck"]])
check("a key a card body names (carded) leaves the alarm: " + out,
      KEYS["stuck"] not in out)
sys.exit(1 if fails else 0)
