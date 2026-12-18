#!/usr/bin/env python3
"""test_deploy_tag.py: the deploy worker's block carries tag "deploy" (#1219).

DEPLOY_WORKER=claude4: only claude4's block has the tag. Unset: no block
has it. The page JS shows it in the header as "claude4 (deploy)".
Run: python3 -I test_deploy_tag.py   Prints PASS/FAIL and "failed N".
"""
import atexit, shutil
import importlib.util, json, os, sys, tempfile, time

H = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


app.STATE = st = tempfile.mkdtemp()
atexit.register(shutil.rmtree, st, True)
os.makedirs(os.path.join(st, "status"))
os.environ["CLAUDE_STATUS_DIRS"] = ""
now = time.time()
app.board = lambda full=False, raw=False: {838: "Now"}
app.has_now_card = lambda n: True
app.manager_name = lambda: "claude"
for n in ("claude3", "claude4"):
    d = os.path.join(st, "status")
    json.dump({"name": n, "time": now - 60, "text": "Running tests"}, open(os.path.join(d, n + ".json"), "w"))
    json.dump({"time": now - 60, "task": "#838 Work"}, open(os.path.join(d, n + ".task"), "w"))


def tags():
    return {b["name"]: b.get("tag", "") for b in app.status_blocks()}


os.environ.pop("DEPLOY_WORKER", None)
check("unset: no tag", set(tags().values()) == {""})
os.environ["DEPLOY_WORKER"] = "claude4"
check("env claude4: tag on claude4 only", tags() == {"claude3": "", "claude4": "deploy"})
json.dump({"time": now, "workers": {}, "deploy_worker": "claude3"}, open(os.path.join(st, "router-heartbeat.json"), "w"))
check("heartbeat key wins", tags() == {"claude3": "deploy", "claude4": ""})
check("page JS shows the tag", 'if(b.tag)nm+=" ("+b.tag+")"' in open(os.path.join(H, "..", "serve-comms-app.py")).read())
print("failed %d" % fails)
sys.exit(1 if fails else 0)
