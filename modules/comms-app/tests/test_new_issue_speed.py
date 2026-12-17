#!/usr/bin/env python3
"""test_new_issue_speed.py: creating an issue is fast (#954).

Before: every Create read the project labels from GitHub again, and
the create (and priority) writes emptied the issue list cache (#86),
so the list reload after Create waited for the full ~7 s read.
Now: labels are cached (LABELS_TTL); after Create the cached list gets
the new issue at the top and is refreshed in the background.
A fake gh (each call 0.3 s, logged) answers; the GitHub list reads
are stubbed with a 1 s sleep. The real handler runs in-process on a
free port. Run: python3 -I test_new_issue_speed.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import atexit, shutil
import http.server, importlib.util, json, os, sys, tempfile, threading, time, urllib.error, urllib.request


def _tmp():
    """A temp folder removed when the test ends (#1020)."""
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    return d


H = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(H, "..", "serve-comms-app.py")
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


d = _tmp()
log = os.path.join(d, "calls")
fake = os.path.join(d, "gh")
with open(fake, "w") as f:
    f.write("""#!/bin/sh
echo "$*" >> "%s"
sleep 0.3
case "$*" in
  *labels*) echo '[{"name":"project:x"},{"name":"bug"}]';;
  *"-X POST repos/o/r/issues --input"*) cat >/dev/null
    echo '{"number":99,"title":"new one","labels":[],"comments":0,"updated_at":"2026-12-16T00:00:00Z"}';;
  *) echo '{}';;
esac
""" % log)
os.chmod(fake, 0o755)
os.environ.update(GH=fake, STATE_DIR=os.path.join(d, "st"), COMMS_REPO="o/r", BOARD="/bin/true")
sp = importlib.util.spec_from_file_location("app", SRC)
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)

reads = []


def slow_issues():  # the ~7 s paged read, shortened to 1 s
    reads.append(1)
    time.sleep(1)
    return [{"number": 5, "title": "old", "labels": [], "comments": 1, "updated_at": "x"}]


app.open_issues = slow_issues
app.newest_comments = lambda: {}
app.open_asks = lambda a, i: {}
app.PRIO_FIELD["id"] = 7  # set_priority: no field lookup


def calls():
    try:
        return open(log).read().splitlines()
    except OSError:
        return []


srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), app.H)
threading.Thread(target=srv.serve_forever, daemon=True).start()
U = "http://127.0.0.1:%d" % srv.server_address[1]


def post_new(project, prio="P2"):
    req = urllib.request.Request(U + "/api/new", data=json.dumps(
        {"title": "t", "prio": prio, "project": project, "body": "b", "token": app.TOKEN}).encode(),
        headers={"Content-Type": "application/json"})
    try:
        r = urllib.request.urlopen(req, timeout=20)
        return r.status, json.loads(r.read())
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")


# --- labels: one read serves the form and the create
labels = json.loads(urllib.request.urlopen(U + "/api/labels", timeout=10).read())
check("form gets the project labels", labels == ["project:x"])
urllib.request.urlopen(U + "/api/labels", timeout=10).read()
check("second form open: no new labels read", sum("labels" in c for c in calls()) == 1)

# --- warm list, then create
app.github_lists()
check("list warm (one read)", len(reads) == 1)
open(log, "w").close()
code, res = post_new("project:x")
check("create answers 200 #99 (%s %s)" % (code, res), code == 200 and res.get("n") == 99)
c = calls()
check("create did not read the labels again: %s" % c, not any("labels" in x for x in c))
check("create = issue POST + priority POST (2 gh calls)", len(c) == 2)

t = time.monotonic()
_, issues = app.github_lists()
dt = time.monotonic() - t
check("list after create answers at once (%.2f s)" % dt, dt < 0.5)
check("the new issue is first in that list", [i["number"] for i in issues][:2] == [99, 5])
time.sleep(1.5)
check("list refreshed once in the background", len(reads) == 2)

# --- a project not in the cached labels reads GitHub once, then 400
open(log, "w").close()
code, _ = post_new("project:nope")
check("unknown project: 400 after one fresh labels read",
      code == 400 and sum("labels" in x for x in calls()) == 1)

# --- the cache expires
app.LABELS_CACHE["t"] -= app.LABELS_TTL + 1
open(log, "w").close()
app.project_labels()
check("labels re-read after LABELS_TTL", sum("labels" in x for x in calls()) == 1)

# --- no list copy (cold start): create still works, list not faked
app.LIST_CACHE = {}
code, _ = post_new("project:x", prio="Auto")
check("cold list: create still 200, cache left empty", code == 200 and app.LIST_CACHE == {})
srv.shutdown()
print("failed", fails)
sys.exit(1 if fails else 0)
