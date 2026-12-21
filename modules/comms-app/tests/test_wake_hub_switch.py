#!/usr/bin/env python3
"""test_wake_hub_switch.py: Wake tap under the replies switch (#1914).
new: hub event only (no wake-request, no WAKE_CMD); hub down -> 502 and
the gap is not used up; old/missing: today's path; refusals kept.
Run: python3 -I test_wake_hub_switch.py"""
import atexit, http.server, importlib.util, json, os, shutil, socketserver
import sys, tempfile, threading

H = os.path.dirname(os.path.abspath(__file__))
D = tempfile.mkdtemp()
atexit.register(shutil.rmtree, D, True)
os.environ["CLAUDE_STATUS_NAME"] = "mgr-test"
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS " if ok else "FAIL ") + name)
    fails += 0 if ok else 1


got = []


class Hub(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        n = int(self.headers.get("Content-Length", 0))
        got.append(json.loads(self.rfile.read(n)))
        self.send_response(201)
        self.send_header("Content-Length", "2")
        self.end_headers()
        self.wfile.write(b"{}")

    def log_message(self, *a):
        pass


class UnixHTTP(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
    daemon_threads = True

    def get_request(self):
        r, _ = super().get_request()
        return r, ("hub", 0)


sock = os.path.join(D, "hub.sock")
srv = UnixHTTP(sock, Hub)
threading.Thread(target=srv.serve_forever, daemon=True).start()
marker = os.path.join(D, "old-action")
os.environ["WAKE_CMD"] = "touch " + marker
app.STATE = D
app.HUB_SOCKET = sock
stop = {"on": False, "one": []}
app.stop_state = lambda: stop
app.status_blocks = lambda: [{"name": "mgr-test", "idle": True},
                             {"name": "claude2", "idle": True},
                             {"name": "busy1", "idle": False}]


def word(w):
    os.makedirs(os.path.join(D, "cutover"), exist_ok=True)
    with open(os.path.join(D, "cutover", "replies"), "w") as f:
        f.write(w)


def tap(name, t):
    if os.path.exists(marker):
        os.remove(marker)
    app.WAKE_LAST.clear()
    code, msg = app.wake(name, now=t)
    threading.Event().wait(0.3)  # old action is a detached process
    return code, os.path.exists(marker), os.path.exists(os.path.join(D, "wake-request"))


word("new")
for i, n in enumerate(("mgr-test", "claude2")):
    got.clear()
    code, old, req = tap(n, 1000 + i)
    check("new %s: 202" % n, code == 202)
    check("new %s: one hub entry" % n, len(got) == 1 and got[0]["body"]["name"] == n)
    check("new %s: no WAKE_CMD, no wake-request" % n, not old and not req)
app.HUB_SOCKET = os.path.join(D, "gone.sock")
code, old, req = tap("claude2", 2000)
check("new, hub down: 502, nothing old", code == 502 and not old and not req)
check("new, hub down: gap not used up", "claude2" not in app.WAKE_LAST)
app.HUB_SOCKET = sock
check("new: busy 409", tap("busy1", 3000)[0] == 409)
check("new: unknown 404", tap("nobody", 3000)[0] == 404)
app.WAKE_LAST["claude2"] = 3000
check("new: gap 429", app.wake("claude2", now=3010)[0] == 429)
stop["one"] = ["claude2"]
check("new: Stop on row 503", tap("claude2", 3100)[0] == 503)
stop["one"] = []
stop["on"] = True
check("new: Stop all 503", tap("claude2", 3100)[0] == 503)
stop["on"] = False
for w in ("old", None):
    if w:
        word(w)
    else:
        os.remove(os.path.join(D, "cutover", "replies"))
    got.clear()
    code, old, req = tap("mgr-test", 4000)
    check("%s: today's path (cmd + wake-request)" % w, code == 202 and old and req)
    if os.path.exists(os.path.join(D, "wake-request")):
        os.remove(os.path.join(D, "wake-request"))
srv.shutdown()
print("failed %d" % fails)
sys.exit(1 if fails else 0)
