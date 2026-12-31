#!/usr/bin/env python3
"""test_chat_case_updates_toggle.py [BASE_URL OUT_DIR] (#1967): the chat
Settings sheet has "Show case updates in chat" (default on). Off hides
the update rows only; the server still records them and the receptionist
prompt still gets them. Static checks always; browser part with args."""
import atexit, importlib.util, os, shutil, sys, tempfile

H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = []
SID = "123e4567-e89b-12d3-a456-426614174000"


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


check("checkbox in the chat settings sheet", '<input type="checkbox" id="showupd"> Show case updates in chat' in src)
check("default on (only '0' turns it off)", 'localStorage.getItem("showupd")!="0"' in src)
check("off hides update rows by CSS, not by dropping them", "body.noupd .c.update{display:none}" in src)
check("receptionist prompt still fed (call site)", "news = unseen_updates(sid) if UUID.fullmatch(sid) else []" in src)
# run unseen_updates for real: the toggle is client-side, so the server
# still hands unseen events to the receptionist, once (#1967)
_td = tempfile.mkdtemp()
atexit.register(shutil.rmtree, _td, True)
os.environ["STATE_DIR"] = _td
_sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(_sp)
_sp.loader.exec_module(app)
app.updates = lambda sid: [{"text": "#5 is in: Verify"}]
app.watch_save({SID: {"told": 0}})
check("unseen_updates returns the new event", app.unseen_updates(SID) == ["#5 is in: Verify"])
check("unseen_updates marks it told", app.unseen_updates(SID) == [])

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

base = sys.argv[1].rstrip("/")
HIST = {"turns": [{"q": "hello", "a": "hi there", "ts": 1, "at": "10:00"}]}
UPD = {"events": [{"text": "#5 is in: Verify", "ts": 2, "at": "10:01"}]}
VIS = "[...document.querySelectorAll('#chatlog .c.update')].filter(e=>e.offsetParent!==null).length"
with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
         else p.chromium.launch(channel="chrome"))
    ctx = b.new_context(viewport={"width": 375, "height": 844}, locale="en-US")
    ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
    page = ctx.new_page()
    page.add_init_script("if(!sessionStorage.x){sessionStorage.x=1;localStorage.setItem('sid','%s')}" % SID)
    page.route("**/api/chat/history/*", lambda r: r.fulfill(json=HIST))
    page.route("**/api/chat/updates/*", lambda r: r.fulfill(json=UPD))
    page.goto(base + "/chat")
    page.wait_for_selector("#chatlog .c.update")
    check("on by default: update row visible", page.evaluate(VIS) == 1)
    page.evaluate("document.getElementById('gear').click()")  # #gear is hidden; the menu calls its click()
    page.screenshot(path=os.path.join(sys.argv[2], "1967-updates-on.png"))
    page.uncheck("#showupd")
    check("off: update row hidden", page.evaluate(VIS) == 0)
    check("off: row still in the page", page.evaluate("document.querySelectorAll('#chatlog .c.update').length") == 1)
    check("off: chat turns still visible", page.evaluate("document.querySelectorAll('#chatlog .c.claude').length") == 1)
    page.screenshot(path=os.path.join(sys.argv[2], "1967-updates-off.png"))
    page.reload()
    page.wait_for_selector("#chatlog .c.claude")
    page.wait_for_selector("#chatlog .c.update", state="attached")  # rows rendered, so "hidden" is real
    check("off persists after reload", page.evaluate(VIS) == 0 and not page.evaluate("document.getElementById('showupd').checked"))
    page.evaluate("document.getElementById('gear').click()")  # #gear is hidden; the menu calls its click()
    page.check("#showupd")
    check("on again: row shows, no data lost", page.evaluate(VIS) == 1)
    ctx.close()
print("failed", len(fails))
sys.exit(1 if fails else 0)
