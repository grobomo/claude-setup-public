#!/usr/bin/env python3
"""test_request_ids_update.py (#4495, part of #1728): the request
numbers a chat turn queued come as ONE separate server update after
the receptionist's reply, all of them in order, never in the reply text.
Own comms-app on a free port, fake claude and fake secretary.
Browser part (BASE_URL OUT_DIR given): 390x844 screenshot of the update.
PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import atexit, json, os, re, shutil, socket, subprocess, sys, tempfile, time
import urllib.error, urllib.request

H = os.path.dirname(os.path.abspath(__file__))
SRV = os.path.join(H, "..", "serve-comms-app.py")
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


T = tempfile.mkdtemp(prefix="request-ids-")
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
blk = "Title: TN\nDetails: d\nPriority: P3\nROUTE: new why N\n"
n = {"three": 3, "one": 1, "refused": 1}[mode]
res = "Done, passing it on.\n" + "".join(blk.replace("N", str(k)) for k in range(n))
print(json.dumps({"result": res, "session_id": "11111111-2222-3333-4444-555555555555",
                  "usage": {"input_tokens": 1}}))
''' % T)
sec = os.path.join(T, "secretary")
open(sec, "w").write(r'''#!/usr/bin/env python3
import os, sys
T = %r
if os.path.exists(os.path.join(T, "fail")):
    sys.exit(1)
f = os.path.join(T, "n")
n = int(open(f).read()) + 1 if os.path.exists(f) else 9601
open(f, "w").write(str(n))
print("queued: item " + str(n))
''' % T)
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


SID = "11111111-2222-3333-4444-555555555555"


def run(mode, fail=False):
    for f in ("n", "fail"):
        if os.path.exists(os.path.join(T, f)):
            os.remove(os.path.join(T, f))
    if fail:
        open(os.path.join(T, "fail"), "w").write("1")
    open(os.path.join(T, "mode"), "w").write(mode)
    code, res = post("/api/chat", {"text": "do things", "sid": SID, "token": TOKEN})
    ev = json.loads(urllib.request.urlopen(base + "/api/chat/updates/" + SID, timeout=30).read())["events"]
    return res.get("answer", ""), [e["text"] for e in ev]


def ids_updates(texts):
    return [t for t in texts if t.startswith("Sent as request")]


ans, ev = run("three")
u = ids_updates(ev)
check("three routes: one update", len(u) == 1, ev)
check("the update names all three ids in order",
      u and u[0] == "Sent as requests item 9601, item 9602 and item 9603", u)
check("no id line in the reply body", "9601" not in ans and "I sent it as request" not in ans, ans)
n_before = len(ev)
ans, ev = run("one")
u = ids_updates(ev)
check("one route: a second update with one id",
      len(ev) == n_before + 1 and u[-1] == "Sent as request item 9601", ev)
n_before = len(ev)
ans, ev = run("refused", fail=True)
check("a refused route adds no update", len(ev) == n_before, ev)
check("a refused route puts no id in the reply", "item 96" not in ans, ans)

if len(sys.argv) < 3:
    print("browser part: no BASE_URL OUT_DIR given, skipped")
    print("failed", len(fails))
    sys.exit(1 if fails else 0)
try:
    from playwright.sync_api import sync_playwright
except ImportError:
    print("SKIP browser part: playwright not installed")
    print("failed", len(fails))
    sys.exit(1 if fails else 0)
evs = [{"at": "10:00 CST", "ts": 1, "text": "item 9590 was taken by the manager"},
       {"at": "10:05 CST", "ts": 3, "text": "Sent as requests item 9601, item 9602 and item 9603"}]
turns = [{"q": "do things", "a": "Done, passing it on.", "ts": 2, "at": "10:05", "routed": ""}]
with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
         else p.chromium.launch(channel="chrome"))
    ctx = b.new_context(viewport={"width": 390, "height": 844}, locale="en-US")
    ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
    page = ctx.new_page()
    for pat, body in (("**/api/chat/history/**", json.dumps({"turns": turns})),
                      ("**/api/chat/updates/**", json.dumps({"events": evs}))):
        page.route(pat, (lambda b_: lambda r: r.fulfill(status=200, content_type="application/json", body=b_))(body))
    page.goto(sys.argv[1] + "/")
    page.wait_for_selector("#chattab")
    page.evaluate("localStorage.setItem('sid','%s')" % SID)
    page.reload()
    page.click("#chattab")
    page.wait_for_selector("#chatpanel", state="visible")
    for _ in range(40):  # the chat lives in an iframe
        fr = [f for f in page.frames if "item 9603" in (f.evaluate("document.body.textContent") or "")]
        if fr:
            break
        page.wait_for_timeout(250)
    cls = fr[0].evaluate("""(function(){var o={};document.querySelectorAll('div.c').forEach(function(d){
      var t=d.textContent;if(t.indexOf('item 9603')>=0)o.ids=d.className;
      if(t.indexOf('item 9590')>=0)o.other=d.className});return o})()""")
    check("ids update styled like another server update", cls.get("ids") == "c update" and cls.get("other") == "c update", cls)
    page.screenshot(path=os.path.join(sys.argv[2], "4495-request-ids-update.png"))
print("failed", len(fails))
sys.exit(1 if fails else 0)
