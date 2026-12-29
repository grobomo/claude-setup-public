#!/usr/bin/env python3
"""test_sticky_notes.py (#3733, part of #1728): the chat sticky-note row.

Chain checks run on notes_chain directly; HTTP checks start the real app
on a free port with a fake claude (no browser, no network). The row's size
limit is checked in the CSS text. PASS/FAIL lines and "failed N"; exit 1
on any failure.
"""
import atexit, json, os, re, shutil, socket, subprocess, sys, tempfile, time
import urllib.error, urllib.request

H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
import notes_chain as nc  # noqa: E402

src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


T = tempfile.mkdtemp(prefix="sticky-")
atexit.register(shutil.rmtree, T, True)

# --- chain: order, done filter, tamper, cut, secrets, mode
S = os.path.join(T, "chain")
os.makedirs(S)
a = nc.add(S, "Which port for the dev app?", "the user", "")
b = nc.add(S, "Approve the deploy", "manager", "11111111-1111-1111-1111-111111111111")
check("2 open notes in order", [n["id"] for n in nc.open_notes(S)] == [a, b])
check("chain file is 0600", oct(os.stat(os.path.join(S, nc.NAME)).st_mode & 0o777) == "0o600")
nc.done_for_sid(S, "11111111-1111-1111-1111-111111111111")
check("done note leaves the open list", [n["id"] for n in nc.open_notes(S)] == [a])
p = os.path.join(S, nc.NAME)
good = open(p).read()
open(p, "w").write(good.replace("dev app", "dev App"))
try:
    nc.open_notes(S)
    check("edited line fails the read", False)
except nc.NotesError:
    check("edited line fails the read", True)
lines = good.splitlines(True)
open(p, "w").write("".join(lines[1:]))
try:
    nc.open_notes(S)
    check("cut first line fails the read", False)
except nc.NotesError:
    check("cut first line fails the read", True)
open(p, "w").write("".join(lines[:-1]))
try:
    nc.open_notes(S)
    check("cut last line fails the read", False)
except nc.NotesError:
    check("cut last line fails the read", True)
open(p, "w").write(good)
check("restored chain reads again", len(nc.open_notes(S)) == 1)
for bad in ("key ghp_" + "a" * 30, "use sk-" + "b" * 24, "password=hunter22x",
            "Bearer " + "c" * 30, "x" * 45):
    try:
        nc.add(S, bad)
        check("secret refused: " + bad[:12], False)
    except ValueError:
        check("secret refused: " + bad[:12], True)
nid = nc.add(S, "long " * 200)
check("text capped at 400", len(nc.open_notes(S)[-1]["ask"]) <= 400)

# --- #3900 step 1: case link and answer records; step 5: follow-up chain
S2 = os.path.join(T, "status")
os.makedirs(S2)
q = nc.add(S2, "Is the dev port 8080?")
nc.link_case(S2, q, 3900)
n = nc.notes(S2)[0]
check("case linked, note still open", (n["case"], n["status"]) == (3900, "open"), n)
nc.answer(S2, q, "Yes, 8080.", 3900)
n = nc.notes(S2)[0]
check("answer written: status answered, text, time, case",
      (n["status"], n["answer"], n["case"]) == ("answered", "Yes, 8080.", 3900) and n["answered_at"] > 0, n)
check("answered note leaves the open list, stays in notes()",
      nc.open_notes(S2) == [] and [x["id"] for x in nc.notes(S2)] == [q])
try:
    nc.answer(S2, q, "token=" + "z" * 20)
    check("secret answer refused", False)
except ValueError:
    check("secret answer refused", True)
# --- #3919 (step 4 of #3900): archive 48 h after ack, or after the answer if ignored
D = 48 * 3600
na = nc.notes(S2)[0]["answered_at"]
check("answered note kept before 48 h", [x["id"] for x in nc.notes(S2, na + D - 60)] == [q])
check("ignored answer archived 48 h after the answer", nc.notes(S2, na + D + 60) == [])
real_time = nc.time.time
nc.time.time = lambda: na + D  # ack seen just before the 48 h run out
nc.ack(S2, q)
nc.time.time = real_time
ka = nc.notes(S2, na)[0]["acked_at"]
check("ack restarts the 48 h", ka == na + D and [x["id"] for x in nc.notes(S2, ka + D - 60)] == [q])
check("acked note archived 48 h after ack", nc.notes(S2, ka + D + 60) == [])
S3 = os.path.join(T, "archive")
os.makedirs(S3)
o = nc.add(S3, "Still waiting")
check("open note never archived", [x["id"] for x in nc.notes(S3, time.time() + 10 * D)] == [o])
f1 = nc.add(S2, "And for prod?", follows=q)
f2 = nc.add(S2, "Which host then?", follows=f1)
check("follow-up links to the old note", nc.notes(S2)[1]["follows"] == q)
check("reading the newest reads the whole chain", [x["id"] for x in nc.thread(S2, f2)] == [q, f1, f2])
try:
    nc.add(S2, "orphan", follows=999)
    check("follow-up of a missing note refused", False)
except ValueError:
    check("follow-up of a missing note refused", True)

# --- CSS: row cap and no space when empty
check("row capped at 20% height", re.search(r"#notes\{[^}]*max-height:20dvh", src) is not None)
check("row scrolls sideways inside itself", re.search(r"#notes\{[^}]*overflow-x:auto", src) is not None)
check("empty row takes no space", "#notes[hidden]{display:none}" in src and '<div id="notes" hidden>' in src)
check("close x is a 44px target", re.search(r"#ndx\{[^}]*min-width:44px;min-height:44px", src) is not None)
check("details close by x, outside tap, swipe down",
      '$("ndx").onclick=cl' in src and "e.target===d" in src and "clientY-y0>60" in src)
check("details show ask, last activity, waits on",
      all(t in src for t in ('"Last activity: "', '"Waits on: "', '$("ndask").textContent')))
check("receptionist tools still exactly Read,Grep,Glob",
      src.count('"--tools", "Read,Grep,Glob"') == 1 and not re.search(r'"--tools", "[^"]*(Write|Edit|Bash)', src))

# --- HTTP with a fake claude
for d in ("st", "rec"):
    os.makedirs(os.path.join(T, d))
SID = "22222222-2222-2222-2222-222222222222"
fake = os.path.join(T, "claude")
open(fake, "w").write("#!/bin/sh\necho '{\"result\":\"hello\",\"session_id\":\"%s\",\"usage\":{}}'\n" % SID)
sec = os.path.join(T, "secretary")
open(sec, "w").write("#!/bin/sh\nexit 0\n")
shutil.copy(os.path.join(H, "fake-gh.py"), os.path.join(T, "gh"))
for f in (fake, sec, os.path.join(T, "gh")):
    os.chmod(f, 0o700)
s = socket.socket()
s.bind(("127.0.0.1", 0))
PORT = s.getsockname()[1]
s.close()
env = dict(os.environ, STATE_DIR=os.path.join(T, "st"), COMMS_REPO="o/r", CLAUDE_BIN=fake,
           SCOPE_CMD="", RECEPTION_DIR=os.path.join(T, "rec"), SECRETARY=sec, GH=os.path.join(T, "gh"),
           WIKI_MD=os.path.join(H, "..", "..", "..", "wiki"), BIND="127.0.0.1", PORT=str(PORT), WEB_TURN="0",
           CLAUDE_STATUS_NAME="claude", COMMS_PEOPLE="127.0.0.1=user1", WG_PEOPLE_FILE=os.path.join(T, "no-wg"))
srv = subprocess.Popen([sys.executable, "-I", os.path.join(H, "..", "serve-comms-app.py")], env=env,
                       stdout=open(os.path.join(T, "log"), "w"), stderr=subprocess.STDOUT)
atexit.register(srv.kill)
base = "http://127.0.0.1:%d" % PORT


def get(u):
    try:
        x = urllib.request.urlopen(base + u, timeout=10)
        return x.status, x.read().decode()
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()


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
        page = get("/chat")[1]
        break
    except OSError:
        time.sleep(0.3)
m = re.search(r'data-token="([^"]+)"', page)
check("app is up", bool(m), open(os.path.join(T, "log")).read()[-400:])
if not m:
    print("failed", len(fails))
    sys.exit(1)
TK = m.group(1)
check("no notes: empty list", json.loads(get("/api/chat/notes")[1])["notes"] == [])
check("add without token refused", post("/api/chat/notes", {"text": "x"})[0] == 403)
check("add with a secret refused", post("/api/chat/notes", {"text": "ghp_" + "a" * 30, "token": TK})[0] == 400)
post("/api/chat/notes", {"text": "first ask", "waits": "the user", "sid": SID, "token": TK})
post("/api/chat/notes", {"text": "second ask", "sid": "", "token": TK})
nc.answer(os.path.join(T, "st"), 2, "the second answer", 81)  # #3900: answered stays listed
x = [n for n in json.loads(get("/api/chat/notes")[1])["notes"] if n["id"] == 2]
check("GET serves status, answer, case, follows",
      x and (x[0]["status"], x[0]["answer"], x[0]["case"], x[0]["follows"]) == ("answered", "the second answer", 81, 0), x)
# #3930: opening an answered note acks it (the 48 h restart is reachable)
check("ack without token refused", post("/api/chat/notes/ack", {"id": 2})[0] == 403)
check("ack of an open note refused", post("/api/chat/notes/ack", {"id": 1, "token": TK})[0] == 404)
check("ack with a bad id refused", post("/api/chat/notes/ack", {"id": "x", "token": TK})[0] == 400)
check("ack of the answered note ok", post("/api/chat/notes/ack", {"id": 2, "token": TK})[0] == 200)
ak = [n for n in nc.notes(os.path.join(T, "st")) if n["id"] == 2]
check("ack lands in the chain", ak and ak[0]["acked_at"] > 0, ak)
js = get("/chat.js")[1]
check("chat.js acks when an answered note opens",
      'fetch("api/chat/notes/ack"' in js and 'x.status!="answered"' in js and 'id="ndans"' in page)
ns = json.loads(get("/api/chat/notes")[1])["notes"]
check("2 open notes give 2 boxes in order", [n["ask"] for n in ns] == ["first ask", "second ask"], ns)
check("details data: ask, last time, waits on", ns[0]["waits"] == "the user" and ns[0]["last"] > 0)
code, r = post("/api/chat", {"text": "hi", "sid": SID, "token": TK})
check("chat answered", code == 200, (code, r))
ns = json.loads(get("/api/chat/notes")[1])["notes"]
check("L4 answer: that box is gone on next read", [n["ask"] for n in ns] == ["second ask"], ns)
cp = os.path.join(T, "st", nc.NAME)
open(cp, "w").write(open(cp).read().replace("second", "SECOND"))
code, body = get("/api/chat/notes")
check("tampered chain: read fails loudly (500 with reason)", code == 500 and "chain" in body, (code, body))
print("failed", len(fails))
sys.exit(1 if fails else 0)
