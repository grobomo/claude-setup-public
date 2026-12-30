#!/usr/bin/env python3
"""test_assign_pick_flow.py [BASE_URL OUT_DIR] (#4341, part of #4322).

Review of PR 3895: (a) the Assign button reads "Assign" at every step of
the pick flow, (b) P0 pick and Assign pick are never both on, (c) two
assigned cards show two bars (screenshot).
Own app on a free port with fake data. Static checks run anywhere; the
browser part (Playwright) runs when BASE_URL OUT_DIR are given.
PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import atexit, json, os, shutil, socket, subprocess, sys, tempfile, time
import urllib.error, urllib.request

H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py"), encoding="utf-8").read()
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


check("P0 button turns Assign pick off when it turns P0 pick on",
      "else{PICK=true;AP=null}p0ui();asgui()}" in src)
check("Assign Next turns P0 pick off when it turns Assign pick on",
      "st.ws=ws;X();PICK=false;AP=st;p0ui();asgui()}" in src)
check("both redraw paths derive the crosshair class from PICK||AP",
      src.count('classList.toggle("p0pick",PICK||!!AP)') == 1
      and src.count('classList.toggle("p0pick",!!(PICK||AP))') == 1)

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

T = tempfile.mkdtemp(prefix="assign-flow-")
atexit.register(shutil.rmtree, T, True)
st = os.path.join(T, "st")
os.makedirs(st)
with open(os.path.join(st, "router-heartbeat.json"), "w") as f:
    json.dump({"workers": ["claude3", "claude5"]}, f)
shutil.copy(os.path.join(H, "fake-gh.py"), os.path.join(T, "gh"))
os.chmod(os.path.join(T, "gh"), 0o700)
s = socket.socket()
s.bind(("127.0.0.1", 0))
PORT = s.getsockname()[1]
s.close()
env = dict(os.environ, STATE_DIR=st, COMMS_REPO="o/r", GH=os.path.join(T, "gh"), BIND="127.0.0.1",
           PORT=str(PORT), WEB_TURN="0", COMMS_PEOPLE="127.0.0.1=user1",
           WG_PEOPLE_FILE=os.path.join(T, "no-wg"), WIKI_MD=os.path.join(H, "..", "..", "..", "wiki"))
srv = subprocess.Popen([sys.executable, "-I", os.path.join(H, "..", "serve-comms-app.py")], env=env,
                       stdout=open(os.path.join(T, "log"), "w"), stderr=subprocess.STDOUT)
atexit.register(srv.kill)
base = "http://127.0.0.1:%d" % PORT
for _ in range(60):
    try:
        urllib.request.urlopen(base + "/api/assign", timeout=5)
        break
    except OSError:
        time.sleep(0.3)

with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
         else p.chromium.launch(channel="chrome"))
    ctx = b.new_context(viewport={"width": 375, "height": 844}, locale="en-US")
    ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
    pg = ctx.new_page()
    posts = []
    pg.on("request", lambda r: posts.append(r.post_data) if r.method == "POST" and "api/assign" in r.url else None)
    pg.goto(base + "/")
    pg.wait_for_selector("#usage")
    pg.wait_for_selector("#asgb", state="attached")
    if not pg.is_visible("#asgb"):
        pg.click("#usage")  # the stop bar sits in the folded status panel
    pg.wait_for_selector("#asgb")

    def label():
        return pg.text_content("#asgb")

    def pick_mode():
        return pg.evaluate("document.body.classList.contains('p0pick')")

    def bar():
        return pg.text_content("#asgbars") or ""

    def wait_card():
        pg.wait_for_selector("#list li:not(.grp)")

    check("idle: button reads Assign", label() == "Assign", label())
    pg.click("#asgb")
    pg.wait_for_selector("#asgdlg button")
    check("duration step: button reads Assign", label() == "Assign", label())
    pg.click("#asgdlg >> text=1 hour")
    pg.wait_for_selector("#asgdlg input[type=checkbox]")
    check("worker step: button reads Assign", label() == "Assign", label())
    pg.click("#asgdlg input[value=claude3]")
    pg.click("#asgdlg >> text=Next")
    pg.wait_for_selector("text=Tap the card to assign")
    check("pick mode: button reads Assign", label() == "Assign", label())
    check("pick mode: crosshair class on", pick_mode())
    # P0 button while Assign pick is on: Assign pick must end
    pg.click("#p0b")
    check("P0 pick starts, Assign pick is off",
          "Tap the card to assign" not in bar() and "Tap the card to make P0" in (pg.text_content("#p0bar") or ""),
          (bar(), pg.text_content("#p0bar")))
    check("P0 pick: crosshair on", pick_mode())
    # Assign pick while P0 pick is on: P0 pick must end
    pg.click("#asgb")
    pg.click("#asgdlg >> text=1 hour")
    pg.click("#asgdlg input[value=claude3]")
    pg.click("#asgdlg >> text=Next")
    pg.wait_for_selector("text=Tap the card to assign")
    check("Assign pick starts, P0 pick is off",
          pg.evaluate("document.getElementById('p0bar').hidden"), pg.text_content("#p0bar"))
    # a tap on a card assigns it and does not open it
    wait_card()
    pg.click("#list li:not(.grp) >> nth=0")
    for _ in range(50):
        if posts:
            break
        pg.wait_for_timeout(100)
    check("card tap posts one assignment", len(posts) == 1 and '"claude3"' in posts[0], posts)
    pg.wait_for_selector("#asgbars .abar")
    check("after the pick: button reads Assign", label() == "Assign", label())
    check("after the pick: crosshair off", not pick_mode())
    check("after the pick: one bar names the worker", "claude3" in bar() and "End all" in bar(), bar())
    # Cancel keeps the label too
    pg.click("#asgb")
    pg.wait_for_selector("#asgdlg >> text=How long?")
    pg.click("#asgdlg button:has-text('Cancel')")
    check("after Cancel: button reads Assign", label() == "Assign", label())
    # two cards, two bars (screenshot for the PR)
    tok = open(os.path.join(st, "comms-app-token")).read().strip()
    for n, w in ((11, "claude5"), (12, "claude3")):
        rq = urllib.request.Request(base + "/api/assign", json.dumps(
            {"workers": [w], "n": n, "until": None, "token": tok}).encode(), {"Content-Type": "application/json"})
        urllib.request.urlopen(rq, timeout=20).read()
    pg.reload()
    pg.wait_for_selector("#asgb", state="attached")
    if not pg.is_visible("#asgb"):
        pg.click("#usage")
    pg.wait_for_selector("#asgbars .abar >> nth=1")
    check("two assigned cards: two bars", pg.locator("#asgbars .abar").count() == 2, bar())
    pg.screenshot(path=os.path.join(sys.argv[2], "4341-assign-two-bars.png"))
    b.close()
print("failed", len(fails))
sys.exit(1 if fails else 0)
