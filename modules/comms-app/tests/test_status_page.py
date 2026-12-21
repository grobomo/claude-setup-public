#!/usr/bin/env python3
"""test_status_page.py: hub status page, X5 of rebuild-phase-6 (#1842).

A fake hub on a Unix socket answers GET /status with a seeded body (2
tasks, 1 deadline, 1 case, 5 slots, a sync lag, a last tick time); its
keys are checked against the contract so the fake cannot drift. Then
the real serve-comms-app.py on a free port serves /hub: each value is
shown, every line fits 38 columns, a stale tick says STALE, and with
the hub stopped the page shows the saved copy and its age.
Run: python3 -I test_status_page.py  (PASS/FAIL lines, "failed N")
"""
import atexit, http.server, json, os, shutil, socket, socketserver
import subprocess, sys, tempfile, threading, time, urllib.request

H = os.path.dirname(os.path.abspath(__file__))
APP = os.path.join(H, "..")
SRC = os.path.join(APP, "serve-comms-app.py")
CONTRACT = os.path.join(APP, "..", "hub", "contract", "hub-api.json")
sys.path.insert(0, APP)
import status_page  # noqa: E402

fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


NOW = 1766300000
BODY = {"now": NOW, "tasks_ready": 1, "tasks_claimed": 1, "tasks_done": 0,
        "deadlines_due": [{"id": "d1", "due_at": NOW + 3600,
                           "state": "pending", "note": "renew cert"}],
        "cases_open": [{"id": "c1", "kind": "disk", "state": "open",
                        "text": "disk 91% full", "owner": "ci"}],
        "slots_busy": 2, "slots_free": 3, "sync_lag": 42,
        "last_tick_at": NOW - 60}
seen = {}

sch = json.load(open(CONTRACT))["types"]["Status"]
check("seed keys are all in the contract Status",
      set(BODY) <= set(sch["properties"]) and set(sch["required"]) <= set(BODY))


class Fake(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def do_GET(self):
        seen["token"] = self.headers.get("X-Agent-Token")
        d = json.dumps(BODY).encode()
        self.send_response(200 if self.path == "/status" else 404)
        self.send_header("Content-Length", str(len(d)))
        self.end_headers()
        self.wfile.write(d)


class US(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
    daemon_threads = True

    def get_request(self):
        return self.socket.accept()[0], ("local", 0)


d = tempfile.mkdtemp()
atexit.register(shutil.rmtree, d, True)
sock = os.path.join(d, "hub.sock")
tok = os.path.join(d, "token")
with open(tok, "w") as f:
    f.write("t-secret\n")
hub = US(sock, Fake)
threading.Thread(target=hub.serve_forever, daemon=True).start()
st = os.path.join(d, "st")


def lines(t):
    return t.split("\n")


# 1. module, hub up
j, age, err = status_page.read_status(st, sock, tok)
t = status_page.render_text(j, age, err)
check("hub up: read, no age", j is not None and age is None and err == "")
check("token sent", seen.get("token") == "t-secret")
check("token never shown", "t-secret" not in t)
check("sync lag shown", "Board sync lag: 42 s" in t)
check("last tick shown with age", "Last tick: " in t and "60 s ago" in t)
check("fresh tick not stale", "STALE" not in t)
check("2 tasks shown", "1 ready, 1 claimed" in t and "0 done" in t)
check("5 slots shown", "2 busy, 3 free" in t)
check("1 deadline shown", "Deadlines next 24 h: 1" in t and "renew cert" in t)
check("1 case shown", "Open cases: 1" in t and "disk 91% full (ci)" in t)
check("every line <= 38 cols", all(len(x) <= 38 for x in lines(t)))
check("mirror saved", os.path.exists(os.path.join(st, status_page.MIRROR)))

# 2. stale tick, lag absent (contract: field left out until sync exists)
old = dict(BODY, last_tick_at=NOW - 3 * 3600)
del old["sync_lag"]
t2 = status_page.render_text(old, None, "")
check("stale tick says STALE", "3 h ago, STALE" in t2)
check("no lag says not set up", "Board sync lag: not set up" in t2)
long = dict(BODY, cases_open=[{"id": "c", "text": "x" * 80}])
check("long case cut to 38", all(len(x) <= 38 for x in
                                 lines(status_page.render_text(long, None, ""))))

# 3. real server /hub
gh = os.path.join(d, "gh")
with open(gh, "w") as f:
    f.write("#!/bin/sh\necho '{}'\n")
os.chmod(gh, 0o755)
s = socket.socket()
s.bind(("127.0.0.1", 0))
port = s.getsockname()[1]
s.close()
env = dict(os.environ, GH=gh, STATE_DIR=st, COMMS_REPO="o/r",
           BIND="127.0.0.1", PORT=str(port), COMMS_PEOPLE="127.0.0.1=user1",
           COMMS_LIVE_DIR=os.path.join(d, "live"),
           HUB_SOCKET=sock, HUB_TOKEN_FILE=tok)
p = subprocess.Popen([sys.executable, "-I", SRC], env=env,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def get(path):
    for _ in range(40):
        try:
            r = urllib.request.urlopen("http://127.0.0.1:%d%s" % (port, path),
                                       timeout=5)
            return r.status, r.read().decode()
        except urllib.error.HTTPError as e:
            return e.code, ""
        except OSError:
            time.sleep(0.3)
    return 0, ""


try:
    c, body = get("/hub")
    check("/hub 200 shows lag and tick",
          c == 200 and "Board sync lag: 42 s" in body and "Last tick: " in body)
    check("/hub says hub answering", "Hub: answering" in body)
    # 4. hub stopped: the saved copy and its age
    hub.shutdown()
    hub.server_close()
    os.unlink(sock)
    c, body = get("/hub")
    check("/hub with hub down shows saved copy",
          c == 200 and "Hub: NOT answering" in body
          and "Saved copy from " in body and "Board sync lag: 42 s" in body)
finally:
    p.terminate()
    p.wait(10)

# 5. nothing set, nothing saved
e = tempfile.mkdtemp(dir=d)
j, age, err = status_page.read_status(e, "", "")
check("no hub, no copy: plain words",
      status_page.render_text(j, age, err).startswith("Hub not set up yet"))

if __name__ == "__main__":
    print(f"failed {fails}")
    sys.exit(1 if fails else 0)
