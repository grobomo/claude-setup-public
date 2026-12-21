"""Driver for scenario banner-bell (#1777). Env: HUB_SOCK HUB_CLOCK_FILE REPO HARNESS_DIR."""
import json
import os
import subprocess
import sys
import atexit
import shutil
import tempfile
import threading
import time

E = os.environ
sys.path.insert(0, os.path.join(E["REPO"], "modules", "runner"))
sys.path.insert(0, E["HARNESS_DIR"])
import brief  # noqa: E402
import heartbeat  # noqa: E402
import hubclient  # noqa: E402

BELL = os.path.join(E["REPO"], "modules", "hooks", "bell.py")


def fail(msg):
    print("FAIL: " + msg)
    sys.exit(1)


def api(method, path, body=None):
    st, out = hubclient.call(E["HUB_SOCK"], method, path, body)
    if st >= 400:
        fail("%s %s -> %d %s" % (method, path, st, out))
    return out


def advance(sec):  # the fake clock: write the file (clock.sh does the same)
    with open(E["HUB_CLOCK_FILE"]) as f:
        now = int(f.read())
    with open(E["HUB_CLOCK_FILE"] + ".tmp", "w") as f:
        f.write("%d\n" % (now + sec))
    os.replace(E["HUB_CLOCK_FILE"] + ".tmp", E["HUB_CLOCK_FILE"])


def hook(run_dir):
    p = subprocess.run([sys.executable, "-I", BELL], input="{}", capture_output=True,
                       text=True, env={"PATH": E["PATH"], "RUN_DIR": run_dir})
    if p.returncode != 0:
        fail("bell hook exit %d: %s" % (p.returncode, p.stderr))
    return p.stdout


with open(E["HUB_CLOCK_FILE"]) as f:
    now = int(f.read())

# 1. the banner is first and holds all five fields
text = brief.build_brief({"now": now, "deadline": now + 3600, "promises": ["reply"],
                          "oldest_user_item_at": now - 600,
                          "task": {"id": "t", "title": "T"}})
if not text.startswith("== TIME BANNER =="):
    fail("brief does not start with the banner")
for field in ("Now:", "Task deadline:", "Time left:", "Open promises:", "Oldest user item waiting:"):
    if field not in text.split("== TASK")[0]:
        fail("banner lacks " + field)
print("banner ok")

# 2. a claimed task, the real follow loop, a run dir
task = api("POST", "/tasks", {"title": "T"})["id"]
lease = api("POST", "/tasks/%s/claim" % task, {"ttl": 7200})["id"]
run_dir = tempfile.mkdtemp()
atexit.register(shutil.rmtree, run_dir, True)
heartbeat.write_bell(run_dir, {"bell": 0, "messages": 0, "task": task})
hb = heartbeat.Heartbeat(E["HUB_SOCK"], "harness", lease, task, 7200, run_dir, every=0.2)
hb.start()


def bell_value():
    with open(os.path.join(run_dir, "bell.json")) as f:
        return json.load(f).get("bell", 0)


def wait_for_bell(limit=5.0):  # bounded poll: the fake clock never waits, at most `limit` real seconds
    end = time.monotonic() + limit
    w = threading.Event()
    while time.monotonic() < end:
        if bell_value() > 0:
            return True
        w.wait(0.1)
    return False


try:
    if hook(run_dir) != "":
        fail("bell line before any bell")
    advance(15 * 60)
    d = api("POST", "/deadlines", {"task_id": task, "due_at": now + 900})["id"]
    api("POST", "/deadlines/%s/fire" % d)
    if not wait_for_bell():
        fail("follow loop never wrote the bell within the bound")
    out = hook(run_dir)
    lines = [ln for ln in out.splitlines() if ln.strip()]
    if len(lines) != 1 or "BELL:" not in json.loads(lines[0])["hookSpecificOutput"]["additionalContext"]:
        fail("want exactly one bell line, got %r" % out)
    if hook(run_dir) != "":
        fail("the same bell was printed twice")
    print("bell once ok")
finally:
    hb.stop()
