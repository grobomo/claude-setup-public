#!/usr/bin/env python3
"""test_new_issue_timeout.py: the new issue form never hangs (#894).

The form showed "creating..." forever when the server was swapping.
Server: /api/new has a total gh time budget (NEW_BUDGET_S); a fake
slow gh makes it answer 502 "server slow" inside the bound. Client:
no node here, so the page JS is checked as text (every phone-facing
write goes through tfetch, which aborts after NEW_TIMEOUT_MS).
Run: python3 -I test_new_issue_timeout.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import atexit, shutil
import importlib.util, json, os, re, socket, subprocess, sys, tempfile, time, urllib.request


def _tmp():
    """A temp folder removed when the test ends (#1020)."""
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    return d


H = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(H, "..", "serve-comms-app.py")
src = open(SRC).read()
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


# --- client (text checks)
i = src.index("window.tfetch=")
tf = src[i:src.index("window.picShrink=", i)]
check("tfetch uses an AbortController and a timer", "new AbortController()" in tf and "setTimeout(" in tf and "c.abort()" in tf)
check("tfetch passes the signal to fetch", "o.signal=c.signal" in tf and "fetch(u,o)" in tf)
check("tfetch turns AbortError into the timeout text", 'e.name=="AbortError"' in tf and ":window.TIMEOUT_TEXT" in tf)
check("timeout is 90 s", "window.NEW_TIMEOUT_MS=90000" in src)
check("timeout text says to check the board",
      'TIMEOUT_TEXT="timed out: the server is slow; check the board before you try again"' in src)
i = src.index('g("ncreate").onclick=')
nc = src[i:src.index("SKETCH_PAGE", i)]
check("ncreate sends api/new through tfetch", 'tfetch("api/new"' in nc and 'fetch("api/new"' not in nc.replace('tfetch("api/new"', ""))
check("ncreate shows the timeout text, not only 'no connection'", 'typeof w=="string"?w:"failed: no connection"' in nc)
check("ncreate keeps the typed text on failure (cleared only on success)",
      nc.index('g("ntitle").value=""') > nc.index("if(!r.ok)"))
check("new-form uploads (npost) use tfetch", "function npost(u,o){o.token=T;return tfetch(" in src)
check("reply-page upload uses tfetch", 'e.p=tfetch("api/upload"' in src)
bare = re.findall(r'(?<![A-Za-z.])fetch\("api/(?:new|upload)"', src)
check("no bare fetch of api/new or api/upload left", not bare)

# --- server: gh() budget, unit
d = _tmp()
slow = os.path.join(d, "gh")
open(slow, "w").write('#!/bin/sh\ncase "$*" in *labels*) echo \'[{"name":"project:x"}]\';; *) sleep 30;; esac\n')
os.chmod(slow, 0o755)
os.environ.update(GH=slow, STATE_DIR=os.path.join(d, "st"), COMMS_REPO="o/r")
sp = importlib.util.spec_from_file_location("app", SRC)
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
app.GH_DEADLINE.t = time.monotonic() + 3
t0 = time.monotonic()
try:
    app.gh("x")
    err = ""
except RuntimeError as e:
    err = str(e)
dt = time.monotonic() - t0
check("gh() stops at the deadline, not 60 s (%.1f s)" % dt, "slow" in err and dt < 5)
t0 = time.monotonic()
try:
    app.gh("y")
    err = ""
except RuntimeError as e:
    err = str(e)
check("a second call after the deadline fails at once", "time limit" in err and time.monotonic() - t0 < 1)
app.GH_DEADLINE.t = None

# --- server: the real handler, throwaway copy on a free port
s = socket.socket(); s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]; s.close()
env = dict(os.environ, BIND="127.0.0.1", PORT=str(port), NEW_BUDGET_S="4", COMMS_PEOPLE="127.0.0.1=user1",
           COMMS_LIVE_DIR=os.path.join(d, "live"))
p = subprocess.Popen([sys.executable, "-I", SRC], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
U = "http://127.0.0.1:%d" % port
try:
    page = ""
    for _ in range(30):
        try:
            page = urllib.request.urlopen(U + "/", timeout=3).read().decode()
            break
        except Exception:
            time.sleep(0.3)
    m = re.search(r'data-token="([^"]*)"', page)
    tok = m.group(1) if m else ""
    req = urllib.request.Request(U + "/api/new", data=json.dumps(
        {"title": "t", "prio": "Auto", "project": "project:x", "body": "b", "token": tok}).encode(),
        headers={"Content-Type": "application/json"})
    t0 = time.monotonic()
    try:
        urllib.request.urlopen(req, timeout=20)
        code, body = 200, ""
    except urllib.error.HTTPError as e:
        code, body = e.code, e.read().decode()
    dt = time.monotonic() - t0
    check("slow gh: /api/new answers 502 within the bound (%.1f s, %s)" % (dt, code), code == 502 and dt < 9)
    check("the reply says the server is slow", "server slow" in body)
finally:
    p.kill()
print("failed", fails)
sys.exit(1 if fails else 0)
