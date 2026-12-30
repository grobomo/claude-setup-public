#!/usr/bin/env python3
"""test_comms_app_assign.py: Assign button server side and page (#4322).

Real serve-comms-app.py on a free port, temp STATE_DIR, real
tools/assign-worker. Checks: two workers on one card give one bar group
with both names; two cards give two groups; a time-limited assignment
ends; End all clears it; bad input is refused; the page has the button
and the pick text. Run: python3 -I tests/test_comms_app_assign.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import atexit, json, os, shutil, socket, subprocess, sys, tempfile, time
import urllib.request

R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SRC = os.path.join(R, "modules", "comms-app", "serve-comms-app.py")
TOOL = os.path.join(R, "tools", "assign-worker")
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


d = tempfile.mkdtemp()
atexit.register(shutil.rmtree, d, True)
st = os.path.join(d, "st")
os.makedirs(st)
with open(os.path.join(st, "router-heartbeat.json"), "w") as f:
    json.dump({"workers": ["claude3", "claude5", "claude6"]}, f)
gh = os.path.join(d, "gh")
with open(gh, "w") as f:
    f.write("#!/bin/sh\necho '{}'\n")
os.chmod(gh, 0o755)
s = socket.socket()
s.bind(("127.0.0.1", 0))
port = s.getsockname()[1]
s.close()
home = os.path.join(d, "home")
os.makedirs(home)
env = dict(os.environ, GH=gh, STATE_DIR=st, COMMS_REPO="o/r", HOME=home,
           BIND="127.0.0.1", PORT=str(port), COMMS_PEOPLE="127.0.0.1=user1",
           COMMS_LIVE_DIR=os.path.join(d, "live"))
env.pop("REPO", None)
p = subprocess.Popen([sys.executable, "-I", SRC], env=env,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
U = "http://127.0.0.1:%d" % port


def call(path, body=None):
    for _ in range(40):
        try:
            rq = urllib.request.Request(U + path, data=None if body is None else json.dumps(body).encode(),
                                        headers={"Content-Type": "application/json"})
            r = urllib.request.urlopen(rq, timeout=20)
            return r.status, r.read().decode()
        except urllib.error.HTTPError as e:
            return e.code, e.read().decode()
        except OSError:
            time.sleep(0.3)
    return 0, ""


def post(b):
    tok = open(os.path.join(st, "comms-app-token")).read().strip()
    c, t = call("/api/assign", dict(b, token=tok))
    return c, (json.loads(t) if t.startswith("{") else {})


def cards():
    c, t = call("/api/assign")
    return {x["n"]: x for x in json.loads(t)["cards"]} if c == 200 else None


try:
    c, t = call("/api/assign")
    check("GET api/assign 200, no cards yet", c == 200 and json.loads(t)["cards"] == [])
    c, v = post({"workers": ["claude3", "claude5"], "n": 11, "until": None})
    check("assign two workers: 200", c == 200)
    cs = cards()
    check("two workers on one card: ONE group with both names",
          list(cs) == [11] and cs[11]["workers"] == ["claude3", "claude5"])
    c, v = post({"workers": ["claude6"], "n": 12, "until": int(time.time()) + 3600})
    cs = cards()
    check("a second card: two groups", sorted(cs) == [11, 12])
    check("the until time is kept", cs[12]["until"] and not cs[11]["until"])
    check("names list for the worker picker", "claude6" in json.loads(call("/api/assign")[1])["names"])
    with open(os.path.join(st, "ASSIGN-UNTIL", "claude6"), "w") as f:
        f.write(str(int(time.time()) - 1))
    cs = cards()
    check("a duration that has passed ends the assignment", 12 not in cs)
    c, v = post({"workers": ["claude3", "claude5"], "n": 0})
    check("End all: 200 and the card is gone", c == 200 and cards() == {})
    check("bad worker refused", post({"workers": ["nobody"], "n": 5})[0] == 400)
    check("until over 30 days refused",
          post({"workers": ["claude3"], "n": 5, "until": int(time.time()) + 40 * 86400})[0] == 400)
    check("until in the past refused", post({"workers": ["claude3"], "n": 5, "until": 5})[0] == 400)
    c, t = call("/api/assign", {"workers": ["claude3"], "n": 5, "token": "x"})
    check("wrong token refused", c == 403)
    page = open(SRC, encoding="utf-8").read()
    check("page: button reads Assign, pick text", 'el("button","","Assign")' in page and "Tap the card to assign" in page)
    check("page: End all and per-worker End", '"End all"' in page and '"End "+w' in page)
finally:
    p.terminate()
    p.wait(10)

if __name__ == "__main__":
    print(f"failed {fails}")
    sys.exit(1 if fails else 0)
