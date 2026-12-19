#!/usr/bin/env python3
"""test_watching.py: presence for the live issue desk (#1324, plan
wiki/plans/live-issue-desk.md phase 1). The real handler runs on a free
port with a stub issue reader. Checks: a poll with ?watch=1 records the
card in watching.json; a plain open and the how-to preview (?show=50)
do not; the page's liveIssue sends the marker; tools/watching lists a
card seen 44 s ago but not one seen 46 s ago. Run: python3 -I test_watching.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import atexit, importlib.util, json, os, shutil, subprocess, sys, tempfile, threading, urllib.request
import http.server

H = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(H, "..", "..", ".."))
d = tempfile.mkdtemp()
atexit.register(shutil.rmtree, d, True)
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
app.STATE = d
app.issue_cached = lambda n, show=5: {"n": n, "title": "t", "comments": []}
app.record_recent = lambda *a, **k: None
app.LOGIN.enabled = False
fails = 0


def check(name, ok, detail=""):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name + (f" ({detail})" if detail else ""))
    fails += 0 if ok else 1


srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), app.H)
threading.Thread(target=srv.serve_forever, daemon=True).start()
atexit.register(srv.shutdown)
URL = f"http://127.0.0.1:{srv.server_address[1]}/api/issue/"
F = os.path.join(d, "watching.json")


def get(q):
    return urllib.request.urlopen(URL + q, timeout=10).status


def rec():
    try:
        return json.load(open(F))
    except OSError:
        return None


def tool(now=None):
    env = dict(os.environ, STATE_DIR=d)
    if now is not None:
        env["WATCHING_NOW"] = str(now)
    r = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "tools", "watching")],
                       env=env, capture_output=True, text=True, timeout=20)
    return r.stdout.split()


check("W1 plain open: 200 and nothing recorded", get("7") == 200 and rec() is None)
check("W2 how-to preview (?show=50): not recorded", get("7?show=50") == 200 and rec() is None)
check("W3 marked poll: 200 and recorded", get("7?watch=1") == 200 and list((rec() or {})) == ["7"])
get("8?watch=1&show=50")
check("W4 marked poll with show: second card recorded", sorted(rec()) == ["7", "8"])
t7 = rec()["7"]
get("7")
check("W5 a later unmarked open does not refresh the time", rec()["7"] == t7)
check("W6 tools/watching lists both cards", sorted(tool()) == ["7", "8"], tool())
now = t7 + 44
check("W7 seen 44 s ago: listed", "7" in tool(now))
check("W8 seen 46 s ago: not listed", "7" not in tool(t7 + 46))
open(F, "w").write("{broken")
check("W9 a broken file lists nothing, no crash", tool() == [])
os.remove(F)
check("W10 no file lists nothing", tool() == [])
get("9?watch=1")  # a broken/absent file is rebuilt
check("W11 recording works after a broken file", list(rec()) == ["9"])
js = app.JS
i = js.index("function liveIssue()")
check("W12 liveIssue sends ?watch=1", "?watch=1" in js[i:i + 400])
j = js.index('fetch("api/issue/"+n+(SHOW>5?"?show="+SHOW:"")', 0) if 'fetch("api/issue/"+n+(SHOW>5?"?show="+SHOW:"")' in js else -1
check("W13 open_ (card open) has no marker", j >= 0 and "watch" not in js[j:j + 80])
print("failed", fails)
sys.exit(1 if fails else 0)
