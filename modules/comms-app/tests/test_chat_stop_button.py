#!/usr/bin/env python3
"""test_chat_stop_button.py [BASE_URL OUT_DIR] (#3728, part of #1728): a Stop x on
the chat's thinking... line ends the receptionist turn and gives the
question text back.

Starts its own comms-app on a free port with fake data and a fake claude
that sleeps 60 s. Text checks and the HTTP checks run anywhere (no
browser); the browser part (Playwright) runs when BASE_URL OUT_DIR are given
(take-screenshots.sh passes them; BASE_URL is unused: this test starts its own app
with the fake claude).
PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import atexit, json, os, re, shutil, signal, socket, subprocess, sys, tempfile, threading, time
import urllib.error, urllib.request

H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


# Static part: no browser, so the pre-push tests and tools/run-mutation catch it.
check("x button: aria-label Stop, hidden until a turn runs",
      'id="cstop" type="button" aria-label="Stop"' in src and 'function qbusy(b){$("cstop").hidden=!b;' in src)
check("x is at least 44x44", re.search(r"#cstop\{[^}]*min-width:44px;min-height:44px", src) is not None)
check("x sits at the right end of the line", re.search(r"#cstop\{[^}]*margin:0 0 0 auto", src) is not None)
check("server kills the turn's process group", "os.killpg(p.pid, signal.SIGKILL)" in src)
check("cancel route is in the POST list (token checked after)", '"/api/chat/cancel",' in src)

T = tempfile.mkdtemp(prefix="chat-stop-")
atexit.register(shutil.rmtree, T, True)
for d in ("st", "rec"):
    os.makedirs(os.path.join(T, d))
fake = os.path.join(T, "claude")  # a turn that never ends by itself in time
open(fake, "w").write("#!/bin/sh\necho $$ > %s/pid\nsleep 60\n" % T)
sec = os.path.join(T, "secretary")  # records any item routed to the secretary
open(sec, "w").write("#!/bin/sh\necho \"$@\" >> %s/secretary-calls\n" % T)
shutil.copy(os.path.join(H, "fake-gh.py"), os.path.join(T, "gh"))
for f in (fake, sec, os.path.join(T, "gh")):
    os.chmod(f, 0o700)
s = socket.socket()
s.bind(("127.0.0.1", 0))
PORT = s.getsockname()[1]
s.close()
env = dict(os.environ, STATE_DIR=os.path.join(T, "st"), COMMS_REPO="o/r", CLAUDE_BIN=fake,
           SCOPE_CMD="", RECEPTION_DIR=os.path.join(T, "rec"), SECRETARY=sec, GH=os.path.join(T, "gh"),
           WIKI_MD=os.path.join(H, "..", "..", "..", "wiki"), BIND="127.0.0.1", PORT=str(PORT), WEB_TURN="0", CLAUDE_STATUS_NAME="claude",
           COMMS_PEOPLE="127.0.0.1=user1", WG_PEOPLE_FILE=os.path.join(T, "no-wg"))
srv = subprocess.Popen([sys.executable, "-I", os.path.join(H, "..", "serve-comms-app.py")], env=env,
                       stdout=open(os.path.join(T, "log"), "w"), stderr=subprocess.STDOUT)
atexit.register(srv.kill)
atexit.register(lambda: os.environ.get("CS_LOG") and print(open(os.path.join(T, "log")).read()[-1500:]))
base = "http://127.0.0.1:%d" % PORT


def get(u):
    return urllib.request.urlopen(base + u, timeout=10).read().decode()


def post(u, body):
    r = urllib.request.Request(base + u, json.dumps(body).encode(), {"Content-Type": "application/json"})
    try:
        x = urllib.request.urlopen(r, timeout=90)
        return x.status, json.loads(x.read())
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")


page = ""
for _ in range(60):
    try:
        page = get("/chat")
        break
    except OSError:
        time.sleep(0.3)
m = re.search(r'data-token="([^"]+)"', page)
check("app is up and the chat page has a token", bool(m), open(os.path.join(T, "log")).read()[-400:])
if not m:
    print("failed", len(fails))
    sys.exit(1)
TOKEN = m.group(1)


def alive():
    try:
        pid = int(open(os.path.join(T, "pid")).read())
        os.kill(pid, 0)
        return True
    except (OSError, ValueError):
        return False


def gone_within(sec_):
    t = time.time()
    while time.time() - t < sec_:
        if os.path.exists(os.path.join(T, "pid")) and not alive():
            return True
        time.sleep(0.1)
    return False


def start_turn(text):
    out = []
    th = threading.Thread(target=lambda: out.append(post("/api/chat", {"text": text, "sid": "", "token": TOKEN})))
    th.start()
    for _ in range(100):
        if os.path.exists(os.path.join(T, "pid")) and alive():
            break
        time.sleep(0.1)
    return th, out


th, out = start_turn("question one")
code, _ = post("/api/chat/cancel", {})  # no token
check("cancel without the token: 4xx", 400 <= code < 500, code)
check("cancel without the token: the turn keeps running", alive())
code, res = post("/api/chat/cancel", {"token": TOKEN})
check("cancel with the token: 200", code == 200, (code, res))
check("fake claude process gone within 5 s", gone_within(5))
th.join(10)
check("the turn answers cancelled with the question text back",
      out and out[0][0] == 200 and out[0][1].get("cancelled") and out[0][1].get("text") == "question one", out)
check("no item routed to the secretary", not os.path.exists(os.path.join(T, "secretary-calls")))
check("no chat logged", not os.path.exists(os.path.join(T, "st", "receptionist-chats.jsonl")))
code, res = post("/api/chat/cancel", {"token": TOKEN})
check("cancel with nothing running: 409", code == 409, (code, res))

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

os.remove(os.path.join(T, "pid"))
with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
         else p.chromium.launch(channel="chrome"))
    ctx = b.new_context(viewport={"width": 375, "height": 844}, locale="en-US")
    ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
    page = ctx.new_page()
    page.goto(base + "/chat")
    page.wait_for_selector("#q")
    check("idle: no x", page.evaluate("document.getElementById('cstop').hidden"))
    page.fill("#q", "please stop this")
    page.click("#qsend")
    page.wait_for_selector("#cstop:not([hidden])")
    r = page.evaluate("(()=>{const x=document.getElementById('cstop').getBoundingClientRect(),"
                      "m=document.getElementById('msg').getBoundingClientRect();"
                      "return {w:x.width,h:x.height,right:x.right,mr:m.right,mt:m.top,mb:m.bottom,"
                      "xt:x.top,xb:x.bottom,vw:innerWidth,txt:document.getElementById('msg').textContent}})()")
    check("x is >= 44x44", r["w"] >= 44 and r["h"] >= 44, r)
    check("x is at the right end of the thinking... line",
          r["txt"] == "thinking..." and r["right"] > r["vw"] - 40 and r["xt"] < r["mb"] and r["xb"] > r["mt"], r)
    check("Send disabled while thinking", page.evaluate("document.getElementById('qsend').disabled"))
    page.screenshot(path=os.path.join(sys.argv[2], "3728-chat-stop.png"))
    for _ in range(100):  # the turn must be running, or Stop has nothing to kill (409)
        if os.path.exists(os.path.join(T, "pid")) and alive():
            break
        page.wait_for_timeout(100)
    # #4212: a refused Stop shows the server's answer on the thinking line
    page.route("**/api/chat/cancel", lambda r: r.fulfill(status=409, json={"error": "nothing running"}))
    page.get_by_label("Stop", exact=True).click()
    # poll, not wait_for_function: the app CSP forbids string eval
    for _ in range(50):
        if (page.text_content("#msg") or "").startswith("stop: "):
            break
        page.wait_for_timeout(100)
    check("a 409 Stop shows its answer", page.text_content("#msg") == "stop: nothing running",
          page.text_content("#msg"))
    page.unroute("**/api/chat/cancel")
    page.get_by_label("Stop", exact=True).click()
    check("fake claude gone within 5 s of the tap", gone_within(5))
    for _ in range(40):
        if page.evaluate("!document.getElementById('qsend').disabled"):
            break
        page.wait_for_timeout(250)
    check("question text back in the message box", page.input_value("#q") == "please stop this",
          page.input_value("#q"))
    check("Send enabled again", page.evaluate("!document.getElementById('qsend').disabled"))
    check("x hidden again", page.evaluate("document.getElementById('cstop').hidden"))
    check("still no item routed", not os.path.exists(os.path.join(T, "secretary-calls")))
    # a turn that ends by itself never shows the x
    page.route("**/api/chat", lambda r: r.fulfill(json={"answer": "hi", "sid": "", "routed": "", "fresh": False}))
    page.fill("#q", "quick one")
    page.click("#qsend")
    page.wait_for_selector("#chatlog .claude")
    check("a turn that ends by itself: no x", page.evaluate("document.getElementById('cstop').hidden"))
    b.close()
print("failed", len(fails))
sys.exit(1 if fails else 0)
