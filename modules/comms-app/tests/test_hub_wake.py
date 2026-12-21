#!/usr/bin/env python3
"""test_hub_wake.py: a Wake tap also writes the hub event (#1879).

A fake hub on a unix socket takes POST /journal. Checks: the tap still
starts today's action (WAKE_CMD) and writes one "wake" entry; with the
hub down (no socket) the tap still starts today's action and says
"wake sent"; a hub that answers 500 gives False, no raise.
Run: python3 -I test_hub_wake.py   Prints PASS/FAIL and "failed N".
"""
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


got, answer = [], [201]


class Hub(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        n = int(self.headers.get("Content-Length", 0))
        got.append((self.path, self.headers.get("Idempotency-Key"), json.loads(self.rfile.read(n))))
        self.send_response(answer[0])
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
app.stop_state = lambda: {"on": False, "one": []}
app.status_blocks = lambda: [{"name": "claude2", "idle": True}]


def tap(t):
    if os.path.exists(marker):
        os.remove(marker)
    code, msg = app.wake("claude2", now=t)
    for _ in range(50):  # the old action is a detached process
        if os.path.exists(marker):
            break
        threading.Event().wait(0.05)
    return code, msg, os.path.exists(marker)


app.HUB_SOCKET = sock
code, msg, old = tap(1000)
check("hub up: wake sent", (code, msg) == (202, "wake sent"))
check("hub up: today's action ran", old)
check("hub up: one wake entry", len(got) == 1 and got[0][0] == "/journal"
      and got[0][2]["task"] == "wake" and got[0][2]["type"] == "wake"
      and got[0][2]["body"] == {"name": "claude2", "time": 1000})
check("hub up: idempotency key per tap", got and got[0][1] == "wake-claude2-1000")

app.HUB_SOCKET = os.path.join(D, "gone.sock")
code, msg, old = tap(2000)
check("hub down: wake sent", (code, msg) == (202, "wake sent"))
check("hub down: today's action ran", old)
check("hub down: no entry", len(got) == 1)

hw = app.hub_wake
answer[0] = 500
check("hub 500: False, no raise", hw.write_wake(sock, "claude2", 3000) is False)
check("no socket set: False", hw.write_wake("", "claude2", 3000) is False)
srv.shutdown()
print("failed %d" % fails)
sys.exit(1 if fails else 0)
