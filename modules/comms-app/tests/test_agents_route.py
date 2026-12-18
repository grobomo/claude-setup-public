#!/usr/bin/env python3
"""test_agents_route.py: /agents and /api/agents on a real server (#1236).

Starts serve-comms-app.py on a free port with a temp STATE_DIR holding
one ci journal (DATE.json) and one ci inbox line, then fetches both
routes. Run: python3 -I test_agents_route.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import atexit, json, os, shutil, socket, subprocess, sys, tempfile, time
import urllib.request

H = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(H, "..", "serve-comms-app.py")
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


d = tempfile.mkdtemp()
atexit.register(shutil.rmtree, d, True)
st = os.path.join(d, "st")
j = os.path.join(st, "roles", "ci", "journal")
os.makedirs(j)
day = time.strftime("%Y-%m-%d")
with open(os.path.join(j, day + ".json"), "w") as f:
    json.dump({"status": "ok", "last_action": "checked <ci>"}, f)
with open(os.path.join(st, "roles", "ci", "inbox.jsonl"), "w") as f:
    f.write('{"run_id": 1}\n')
gh = os.path.join(d, "gh")
with open(gh, "w") as f:
    f.write("#!/bin/sh\necho '{}'\n")
os.chmod(gh, 0o755)
s = socket.socket()
s.bind(("127.0.0.1", 0))
port = s.getsockname()[1]
s.close()
env = dict(os.environ, GH=gh, STATE_DIR=st, COMMS_REPO="o/r",
           BIND="127.0.0.1", PORT=str(port),
           COMMS_PEOPLE="127.0.0.1=user1",
           COMMS_LIVE_DIR=os.path.join(d, "live"))
p = subprocess.Popen([sys.executable, "-I", SRC], env=env,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
U = "http://127.0.0.1:%d" % port


def get(path):
    for _ in range(40):
        try:
            r = urllib.request.urlopen(U + path, timeout=5)
            return r.status, r.headers.get("Content-Type", ""), r.read().decode()
        except urllib.error.HTTPError as e:
            return e.code, "", ""
        except OSError:
            time.sleep(0.3)
    return 0, "", ""


try:
    c, ct, body = get("/api/agents")
    v = {a["name"]: a for a in json.loads(body)} if c == 200 else {}
    check("/api/agents 200 JSON", c == 200 and "ci" in v)
    check("/api/agents ci ok from DATE.json", v.get("ci", {}).get("state") == "ok")
    check("/api/agents ci inbox 1", v.get("ci", {}).get("inbox") == "1")
    check("/api/agents lists every agent", {"ci", "review", "alarm"} <= set(v))
    c, ct, body = get("/agents")
    check("/agents 200 html", c == 200 and "text/html" in ct)
    check("/agents shows the ci block", "ci: ok" in body and "inbox 1" in body)
    check("/agents escapes text", "&lt;ci&gt;" in body and "<ci>" not in body)
finally:
    p.terminate()
    p.wait(10)

if __name__ == "__main__":
    print(f"failed {fails}")
    sys.exit(1 if fails else 0)
