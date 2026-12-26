#!/usr/bin/env python3
"""test_status_page.py: hub status page (#1842, Phase 6 X5).

A fake hub on a unix socket serves a seeded GET /status. Checks the view
(lag, tick time, stale tick, hub down -> mirror with age, 38 columns) and
the /status and /api/status routes on a real server.
Run: python3 -I test_status_page.py   Exit 1 on any FAIL.
"""
import atexit, http.server, json, os, shutil, socket, socketserver, subprocess, sys, tempfile, threading, time, urllib.request

H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
import status_page as sp  # noqa: E402

fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


d = tempfile.mkdtemp()
atexit.register(shutil.rmtree, d, True)
NOW = 1_800_000_000
TOK = "ab12cd34ef56"
tokf = os.path.join(d, "tok")
open(tokf, "w").write(TOK + "\n")
os.environ["HUB_TOKEN_FILE"] = tokf
os.environ.pop("HUB_AGENT_TOKEN", None)
DOC = {"now": NOW, "tasks_ready": 2, "tasks_claimed": 1, "tasks_done": 7,
       "deadlines_due": [{"id": 1}], "cases_open": [{"id": 5, "owner": "mgr"}],
       "slots_busy": 2, "slots_free": 3, "sync_lag": 125, "last_tick_at": NOW - 300}


class UH(socketserver.UnixStreamServer):
    pass


class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def address_string(self):
        return "unix"

    def do_GET(self):
        if self.headers.get("X-Agent-Token") != TOK:
            self.send_response(401)
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        b = json.dumps(DOC).encode()
        self.send_response(200 if self.path == "/status" else 404)
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)


sock = os.path.join(d, "hub.sock")
srv = UH(sock, Handler)
threading.Thread(target=srv.serve_forever, daemon=True).start()
mirror = os.path.join(d, "mirror.json")
json.dump({"hub": "down", "written_at": NOW - 7200, "open_cases": [{"id": 9, "owner": "x"}],
           "running_tasks": [{}, {}]}, open(mirror, "w"))

v = sp.status_view(sock, mirror, NOW)
t = sp.render_text(v)
check("hub up", v["hub"] == "up")
check("shows sync lag", "Sync lag: 2m" in t)
check("shows tick time", "Last tick: 5m ago" in t)
check("fresh tick not stale", "STALE" not in t and not v["stale"])
check("shows tasks/deadlines/slots/cases", all(x in t for x in (
    "2 ready, 1 claimed", "Deadlines due in 24h: 1", "2 busy, 3 free", "#5 mgr")))
DOC["last_tick_at"] = NOW - 4000
t = sp.render_text(sp.status_view(sock, mirror, NOW))
check("old tick shown as stale", "Last tick: 66m ago (STALE)" in t)
del DOC["last_tick_at"]
check("no tick shown as stale", "none yet (STALE)" in sp.render_text(sp.status_view(sock, mirror, NOW)))
check("width <= 38", all(len(l) <= 38 for l in t.splitlines()))
DOC["last_tick_at"] = NOW - 60

dead = os.path.join(d, "none.sock")
v = sp.status_view(dead, mirror, NOW)
t = sp.render_text(v)
check("hub down says so", v["hub"] == "down" and "DOWN" in t)
check("hub down shows mirror and age", "mirror" in t and "2h ago" in t and "#9 x" in t)
check("hub down no mirror", "No mirror" in sp.render_text(sp.status_view(dead, os.path.join(d, "no"), NOW)))

# token: 401 without it, DOWN on token errors, default socket
check("fetch with token is 200", sp.fetch_status(sock) is not None)
os.environ["HUB_TOKEN_FILE"] = os.path.join(d, "nofile")
v = sp.status_view(sock, mirror, NOW)
check("unreadable token file: hub down", v["hub"] == "down" and "DOWN" in sp.render_text(v))
os.environ["HUB_TOKEN_FILE"] = tokf
open(os.path.join(d, "bad"), "w").write("xyz")
os.environ["HUB_TOKEN_FILE"] = os.path.join(d, "bad")
check("non-hex token file: hub down", sp.status_view(sock, mirror, NOW)["hub"] == "down")
os.environ["HUB_TOKEN_FILE"] = tokf
open(os.path.join(d, "wrong"), "w").write("deadbeef")
os.environ["HUB_TOKEN_FILE"] = os.path.join(d, "wrong")
check("wrong token (401): hub down", sp.status_view(sock, mirror, NOW)["hub"] == "down")
os.environ["HUB_TOKEN_FILE"] = tokf
os.environ["HUB_SOCKET"] = sock
check("empty sock_path uses HUB_SOCKET", sp.status_view("", mirror, NOW)["hub"] == "up")
del os.environ["HUB_SOCKET"]

# real server
s = socket.socket()
s.bind(("127.0.0.1", 0))
port = s.getsockname()[1]
s.close()
gh = os.path.join(d, "gh")
open(gh, "w").write("#!/bin/sh\necho '{}'\n")
os.chmod(gh, 0o755)
env = dict(os.environ, GH=gh, STATE_DIR=os.path.join(d, "st"), COMMS_REPO="o/r", BIND="127.0.0.1",
           PORT=str(port), COMMS_PEOPLE="127.0.0.1=user1", COMMS_LIVE_DIR=os.path.join(d, "live"),
           HUB_SOCKET=sock, HUB_MIRROR=mirror)
p = subprocess.Popen([sys.executable, "-I", os.path.join(H, "..", "serve-comms-app.py")], env=env,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def get(path):
    for _ in range(40):
        try:
            r = urllib.request.urlopen("http://127.0.0.1:%d%s" % (port, path), timeout=5)
            return r.status, r.read().decode()
        except urllib.error.HTTPError as e:
            return e.code, ""
        except OSError:
            time.sleep(0.3)
    return 0, ""


try:
    c, b = get("/hub-status")
    check("/hub-status 200 with lag and tick", c == 200 and "Sync lag: " in b and "Last tick: " in b)
    c, b = get("/api/hub-status")
    j = json.loads(b) if c == 200 else {}
    check("/api/hub-status has lag", j.get("lag") == 125 and j.get("hub") == "up")
finally:
    p.terminate()
    p.wait(10)

print("failed %d" % fails)
sys.exit(1 if fails else 0)
