"""#4624: RETIRED-KEY asks the filer's own check (p0_step.py named) when
no ALARM_RETIRED_TITLES_CMD is set: a key named only by a card BODY or by
CLAIMS.carded is not reported; a key named nowhere is. Hermetic: echo and
cat stand in for gh (P0_STEP_TITLES_CMD, P0_STEP_BODY_CMD)."""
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
K = {"none": "dl-aaaa0001", "body": "dl-aaaa0002", "carded": "dl-aaaa0003",
     "title": "dl-aaaa0004"}
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


def run(body_cmd):
    t = tempfile.mkdtemp()
    with open(t + "/p0-step-claims.jsonl.retired", "w") as f:
        for k in K.values():
            f.write(json.dumps({"key": k, "t": NOW - 60, "priority": "user"}) + "\n")
    json.dump({k: 2 for k in K.values()}, open(t + "/p0-step-claims.jsonl.counts", "w"))
    json.dump({K["carded"]: 1}, open(t + "/p0-step-claims.jsonl.carded", "w"))
    open(t + "/titles", "w").write("#9 card for %s\n" % K["title"])
    open(t + "/log", "w").write("")
    open(t + "/body", "w").write(
        "[ \"$1\" = %s ] && echo 7\nexit 0\n" % K["body"])
    os.environ.pop("ALARM_RETIRED_TITLES_CMD", None)
    os.environ.update(PLANNER_STATE_DIR=t, P0_STEP_TITLES_CMD="cat %s/titles" % t,
                      P0_STEP_BODY_CMD=body_cmd.replace("T/", t + "/"),
                      ALARM_RETIRED_MAINLOG_CMD="cat %s/log" % t,
                      P0_STEP_CLAIMS=t + "/p0-step-claims.jsonl")
    r = wa.retired_keys(NOW).get("flow:retiredkey", (0, ""))[1]
    shutil.rmtree(t)
    return r


try:

    out = run("sh T/body")
    check("only the key named nowhere is reported: " + out,
          "RETIRED-KEY: 1 " in out and K["none"] in out)
    for n in ("body", "carded", "title"):
        check(n + " key not reported", K[n] not in out)
    out = run("false")
    check("a failed body search names nothing: the key stays", K["body"] in out)
finally:
    pass
sys.exit(1 if fails else 0)
