#!/usr/bin/env python3
"""test_route_new_title.py (#3880, part of #1728): a ROUTE: new answer
without a Title: line gets one follow-up call in the same session, so
the queued request holds Title:, Details: and Priority: lines.

Starts its own comms-app on a free port with a fake claude (mode file
picks its answers) and a fake secretary that records each queued item.
PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import atexit, json, os, re, shutil, socket, subprocess, sys, tempfile, time
import urllib.error, urllib.request

H = os.path.dirname(os.path.abspath(__file__))
SRV = os.path.join(H, "..", "serve-comms-app.py")
src = open(SRV).read()
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


check("prompt says I sent it, never I filed without a card number",
      "say I sent it, never I filed" in src)

T = tempfile.mkdtemp(prefix="route-title-")
atexit.register(shutil.rmtree, T, True)
for d in ("st", "rec"):
    os.makedirs(os.path.join(T, d))
fake = os.path.join(T, "claude")
open(fake, "w").write(r'''#!/usr/bin/env python3
import json, os, sys
T = %r
a = sys.argv[1:]
open(os.path.join(T, "calls"), "a").write(json.dumps(a) + "\n")
mode = open(os.path.join(T, "mode")).read().strip()
follow = "--resume" in a and "no Title: line" in a[a.index("-p") + 1]
req = "Title: Dark mode\nDetails: the user wants a dark theme\nPriority: P3\n"
if follow:
    res = (req if mode != "never" else "Sorry.") + "ROUTE: new dark mode"
elif mode == "title":
    res = "Passing it on, I sent it.\n" + req + "ROUTE: new dark mode"
else:
    res = "Passing it on, I sent it.\nROUTE: new dark mode"
print(json.dumps({"result": res, "session_id": "11111111-2222-3333-4444-555555555555",
                  "usage": {"input_tokens": 1}}))
''' % T)
sec = os.path.join(T, "secretary")
open(sec, "w").write(r'''#!/usr/bin/env python3
import json, sys
open(%r, "a").write(json.dumps(sys.argv[1:]) + "\n")
print("queued: item 7")
''' % os.path.join(T, "queued"))
shutil.copy(os.path.join(H, "fake-gh.py"), os.path.join(T, "gh"))
for f in (fake, sec, os.path.join(T, "gh")):
    os.chmod(f, 0o700)
s = socket.socket()
s.bind(("127.0.0.1", 0))
PORT = s.getsockname()[1]
s.close()
env = dict(os.environ, STATE_DIR=os.path.join(T, "st"), COMMS_REPO="o/r", CLAUDE_BIN=fake,
           SCOPE_CMD="", RECEPTION_DIR=os.path.join(T, "rec"), SECRETARY=sec, GH=os.path.join(T, "gh"),
           WIKI_MD=os.path.join(H, "..", "..", "..", "wiki"), BIND="127.0.0.1", PORT=str(PORT),
           WEB_TURN="0", CLAUDE_STATUS_NAME="claude",
           HUB_SOCKET=os.path.join(T, "hub.sock"), HUB_AGENT_TOKEN="0" * 64,
           COMMS_PEOPLE="127.0.0.1=user1", WG_PEOPLE_FILE=os.path.join(T, "no-wg"))
LOG = os.path.join(T, "log")
srv = subprocess.Popen([sys.executable, "-I", SRV], env=env,
                       stdout=open(LOG, "w"), stderr=subprocess.STDOUT)
atexit.register(srv.kill)
base = "http://127.0.0.1:%d" % PORT


def post(u, body):
    r = urllib.request.Request(base + u, json.dumps(body).encode(), {"Content-Type": "application/json"})
    try:
        x = urllib.request.urlopen(r, timeout=60)
        return x.status, json.loads(x.read())
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")


page = ""
for _ in range(60):
    try:
        page = urllib.request.urlopen(base + "/chat", timeout=10).read().decode()
        break
    except OSError:
        time.sleep(0.3)
m = re.search(r'data-token="([^"]+)"', page)
check("app is up", bool(m), open(LOG).read()[-400:])
if not m:
    print("failed", len(fails))
    sys.exit(1)
TOKEN = m.group(1)


def turn(mode, sid=""):
    for f in ("calls", "queued"):
        if os.path.exists(os.path.join(T, f)):
            os.remove(os.path.join(T, f))
    open(os.path.join(T, "mode"), "w").write(mode)
    code, res = post("/api/chat", {"text": "please add dark mode", "sid": sid, "token": TOKEN})
    calls = [json.loads(x) for x in open(os.path.join(T, "calls"))]
    q = [json.loads(x) for x in open(os.path.join(T, "queued"))] if os.path.exists(os.path.join(T, "queued")) else []
    return code, res, calls, q


code, res, calls, q = turn("notitle")
check("no Title: one follow-up call", len(calls) == 2, len(calls))
check("follow-up resumes the same session",
      len(calls) == 2 and calls[1][calls[1].index("--resume") + 1] == "11111111-2222-3333-4444-555555555555", calls)
body = q[0][-1] if q else ""
check("queued request holds Title:, Details:, Priority:",
      all(re.search("^" + k, body, re.M) for k in ("Title:", "Details:", "Priority:")), body[-600:])
check("reply ends with one line naming the queued request",
      code == 200 and res.get("answer", "").splitlines()[-1] == "I sent it as request item 7.", res)

# #4606: the logged row of a real turn carries the turn's topic key
# (run_turn sits inside chat(), so topic is in scope there).
row = json.loads(open(os.path.join(T, "st", "receptionist-chats.jsonl")).read().splitlines()[-1])
check("logged row has the turn's topic", "dark" in str(row.get("topic") or ""), row.get("topic"))
check("recent.md shows the Topics block",
      "Topics (#4522" in open(os.path.join(T, "rec", "recent.md")).read())

code, res, calls, q = turn("title")
check("answer with Title: no follow-up call", len(calls) == 1, len(calls))
check("answer with Title: queued", len(q) == 1, q)

code, res, calls, q = turn("never")
check("still no Title: queued anyway", len(calls) == 2 and len(q) == 1, (len(calls), q))
time.sleep(0.3)
check("server log names route: new without Title", "route: new without Title" in open(LOG).read(),
      open(LOG).read()[-400:])

# #3888: recent.md lists each request routed from this chat with its state.
import sqlite3
SID = "11111111-2222-3333-4444-555555555555"
db = sqlite3.connect(os.path.join(T, "st", "secretary.db"))
db.execute("CREATE TABLE items (id INTEGER PRIMARY KEY, status TEXT, note TEXT, title TEXT)")
db.commit()


def recent_after(status, note):
    db.execute("DELETE FROM items")
    if status:
        db.execute("INSERT INTO items VALUES (7, ?, ?, 'chat (new issue?): dark mode')", (status, note))
    db.commit()
    turn("title", SID)
    t = open(os.path.join(T, "rec", "recent.md")).read()
    return t.split("Requests routed from this chat", 1)[-1]


for status, note, want in [("", "", "- item 7: waiting"),
                           ("pending", "", "item 7 chat (new issue?): dark mode: waiting"),
                           ("done", "#42 replied there", ": answered on #42"),
                           ("done", "filed new card #99", ": card #99 filed"),
                           ("done", "not needed, user said so", ": closed: not needed, user said so")]:
    got = recent_after(status, note)
    check("recent.md request state: " + want.strip(": "), want in got, got[:300])
check("recent.md lists the request once", got.count("item 7") == 1, got[:300])

# #3917: a hub hand-off (replies switch new, hub answers with task id
# TID) is listed in recent.md as waiting. Fake hub: any POST -> id.
import http.server, socketserver, threading
TID = "task-3917"


class Hub(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        self.rfile.read(int(self.headers.get("Content-Length") or 0))
        b = json.dumps({"id": TID}).encode()
        self.send_response(201)
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def address_string(self):
        return "hub"

    def log_message(self, *a):
        pass


hub = socketserver.ThreadingUnixStreamServer(os.path.join(T, "hub.sock"), Hub)
threading.Thread(target=hub.serve_forever, daemon=True).start()
os.makedirs(os.path.join(T, "st", "cutover"), exist_ok=True)
open(os.path.join(T, "st", "cutover", "replies"), "w").write("new\n")
recent_after("", "")  # routes via the hub (watch_add hub=TID)
got = recent_after("", "")  # recent.md is written before routing
want = "- hub %s: waiting (hub state not read here)" % TID
check("recent.md lists a hub hand-off as waiting", want in got,
      (got[:300], open(os.path.join(T, "st", "chat-handoff.log")).read()[-300:]))
hub.shutdown()
print("failed", len(fails))
sys.exit(1 if fails else 0)
