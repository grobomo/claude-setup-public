#!/usr/bin/env python3
"""test_refusal_retry_server.py (#5121): a refused EDIT through the real
serve-comms-app.py. Starts the app on a free port with a fake claude
that always ends its reply with an EDIT for an item this chat does not
own, so the first reply and the one retry are both refused. Checks:
the retry ran once in the same session, the answer has no raw
"I did not" line, and the chat log row has a `refused` field.
PASS/FAIL lines, "failed N", exit 1 on any failure."""
import atexit, json, os, re, shutil, socket, subprocess, sys, tempfile, time
import urllib.error, urllib.request

H = os.path.dirname(os.path.abspath(__file__))
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


T = tempfile.mkdtemp(prefix="refusal-srv-")
atexit.register(shutil.rmtree, T, True)
for d in ("st", "rec"):
    os.makedirs(os.path.join(T, d))
fake = os.path.join(T, "claude")
open(fake, "w").write(
    "#!/usr/bin/env python3\nimport json, sys\n"
    "open(%r, 'a').write(json.dumps(' '.join(sys.argv[1:])) + '\\n')\n"
    "print(json.dumps({'result': 'EDIT: item-77\\n"
    "Title: New title', 'session_id': 'aaaaaaaa-1111-2222-3333-444444444444',"
    " 'usage': {}}))\n" % os.path.join(T, "calls"))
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
           WIKI_MD=os.path.join(H, "..", "..", "..", "wiki"), BIND="127.0.0.1", PORT=str(PORT),
           WEB_TURN="0", CLAUDE_STATUS_NAME="claude",
           COMMS_PEOPLE="127.0.0.1=user1", WG_PEOPLE_FILE=os.path.join(T, "no-wg"))
srv = subprocess.Popen([sys.executable, "-I", os.path.join(H, "..", "serve-comms-app.py")], env=env,
                       stdout=open(os.path.join(T, "log"), "w"), stderr=subprocess.STDOUT)
atexit.register(srv.kill)
base = "http://127.0.0.1:%d" % PORT

page = ""
for _ in range(60):
    try:
        page = urllib.request.urlopen(base + "/chat", timeout=10).read().decode()
        break
    except OSError:
        time.sleep(0.3)
m = re.search(r'data-token="([^"]+)"', page)
check("app is up and the chat page has a token", bool(m), open(os.path.join(T, "log")).read()[-400:])
if not m:
    print("failed", len(fails))
    sys.exit(1)
req = urllib.request.Request(base + "/api/chat", json.dumps(
    {"text": "change item 77 please", "sid": "", "token": m.group(1)}).encode(),
    {"Content-Type": "application/json"})
try:
    r = urllib.request.urlopen(req, timeout=90)
    code, res = r.status, json.loads(r.read())
except urllib.error.HTTPError as e:
    code, res = e.code, {}
ans = res.get("answer") or ""
check("chat answered 200", code == 200, (code, res))
calls = [json.loads(x) for x in open(os.path.join(T, "calls"))] if os.path.exists(os.path.join(T, "calls")) else []
check("claude ran twice (turn + one retry)", len(calls) == 2, calls)
check("retry resumed the same session",
      len(calls) == 2 and "--resume aaaaaaaa-1111-2222-3333-444444444444" in calls[1], calls)
check("retry got the server note", len(calls) == 2 and "Server note" in calls[1], calls)
check("answer has no raw refusal line", "I did not" not in ans, ans)
check("answer has the one plain sentence", "I could not make that change" in ans, ans)
rows = [json.loads(x) for x in open(os.path.join(T, "st", "receptionist-chats.jsonl"))]
ref = rows[-1].get("refused") if rows else None
check("log row has a refused field with both refusals",
      isinstance(ref, list) and len(ref) == 2 and all(x.startswith("I did not") for x in ref), rows[-1:])
print("failed", len(fails))
sys.exit(1 if fails else 0)
