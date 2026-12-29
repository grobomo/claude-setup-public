#!/usr/bin/env python3
"""test_chat_jump_button.py BASE_URL OUT_DIR (#3415): in a chat, a new
message keeps the reader's place when scrolled up; a round jump button
(44 px+) with an unread badge takes them to the end.

Browser test (Playwright), run by take-screenshots.sh on the fake-data
app (SHOTS_CMD), or tools/check-comms-app-browser --run THIS_FILE DIR.
The text checks run anywhere; the browser part needs BASE_URL OUT_DIR. FAIL lines and
"failed N"; exit 1 on any failure.
"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
import re
H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


# Static part: runs anywhere (no browser), so the pre-push tests and
# tools/run-mutation can catch a regression too.
check("redraw with st keeps the place (no jump to scrollHeight)",
      'else if(st!=null)B.scrollTop=st;else{PIN="end";pin()}' in src)
check("only a scrolled-up redraw (st set) counts unread",
      "if(st!=null&&LT<1e9&&d.total>LT)JUMPN+=d.total-LT" in src)
check("jump button is a round 44 px button",
      re.search(r"#jump\{[^}]*width:44px;height:44px;border-radius:50%", src) is not None)
check("badge at the button's top left",
      re.search(r"#jumpn\{position:absolute;top:-[^;]*;left:-", src) is not None)
check("tap scrolls to the end", 'B.scrollTop=B.scrollHeight;jupd()' in src)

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
from issue_route import route_issue, watch_issue_requests  # noqa: E402


def wait_js(page, expr, tries=60):
    # poll by evaluate: the app's CSP blocks wait_for_function (#120)
    for _ in range(tries):
        if page.evaluate(expr):
            return
        page.wait_for_timeout(250)
    raise AssertionError('timeout waiting for: ' + expr)

W, H = 375, 844
base = sys.argv[1]
EXTRA = [0]  # new messages the fake GitHub has added so far


def edit(d):
    for i in range(14):  # enough long messages to scroll
        d["comments"].append({"who": "claude", "author": "claude", "id": 5000 + i,
                              "at": "2026-01-03T00:00:00Z", "re": {}, "url": "",
                              "body": "filler message %d\n\nmore text\n\nmore text" % i})
    for i in range(EXTRA[0]):
        d["comments"].append({"who": "claude", "author": "claude", "id": 6000 + i,
                              "at": "2026-01-04T00:00:00Z", "re": {}, "url": "",
                              "body": "new message %d" % i})
    d["total"] = len(d["comments"])


with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
         else p.chromium.launch(channel="chrome"))
    ctx = b.new_context(viewport={"width": W, "height": H}, locale="en-US")
    ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
    page = ctx.new_page()
    watch_issue_requests(page)
    page.goto(base + "/")
    page.wait_for_selector("#list li")
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#comments .c")
    route_issue(page, base, 2, edit)
    state = ("(()=>{const b=document.getElementById('scr'),j=document.getElementById('jump'),"
             "n=document.getElementById('jumpn'),r=j.getBoundingClientRect(),q=n.getBoundingClientRect();"
             "return {top:Math.round(b.scrollTop),end:b.scrollHeight-b.clientHeight,"
             "jv:!j.hidden&&r.height>0,nv:!n.hidden&&q.height>0,nt:n.textContent,"
             "w:r.width,h:r.height,dx:q.left-r.left,dy:q.top-r.top,cnt:document.querySelectorAll('#comments .c').length}})()")
    wait_js(page, "document.querySelectorAll('#comments .c').length>=14")
    wait_js(page, "(()=>{const b=document.getElementById('scr');return b.scrollHeight>b.clientHeight+200})()")
    page.wait_for_timeout(500)
    s = page.evaluate(state)
    check("at the bottom: no jump button", not s["jv"], s)
    EXTRA[0] = 1  # a new message while at the bottom
    wait_js(page, "document.getElementById('comments').textContent.includes('new message 0')")
    page.wait_for_timeout(300)
    s = page.evaluate(state)
    check("new message at the bottom: stays at the end, no button, no badge",
          abs(s["top"] - s["end"]) < 5 and not s["jv"] and not s["nv"], s)
    # scroll up with the wheel (a real reader touch)
    # wheel over the conversation (#scr): answer buttons below it scroll on their own (#3993)
    r = page.evaluate("(()=>{const q=document.getElementById('scr').getBoundingClientRect();return [q.left+q.width/2,q.top+q.height/2]})()")
    page.mouse.move(r[0], r[1])
    page.mouse.wheel(0, -700)
    page.wait_for_timeout(500)
    s0 = page.evaluate(state)
    check("scrolled up: round button, no badge",
          s0["jv"] and not s0["nv"] and s0["top"] < s0["end"] - 100, s0)
    check("button is round and >= 44 px", s0["w"] >= 44 and s0["h"] >= 44 and abs(s0["w"] - s0["h"]) < 1, s0)
    for k in (1, 2):
        EXTRA[0] = 1 + k
        wait_js(page, "document.getElementById('comments').textContent.includes('new message %d')" % k)
        page.wait_for_timeout(300)
        s = page.evaluate(state)
        check("new message %d while scrolled up: place kept" % k, abs(s["top"] - s0["top"]) <= 2, (s, s0))
        check("badge shows %d" % k, s["nv"] and s["nt"] == str(k) and s["jv"], s)
        check("badge at the button's top left", s["dx"] < 5 and s["dy"] < 5, s)
    page.screenshot(path=os.path.join(sys.argv[2], "3415-jump-button.png"))
    page.click("#jump")
    page.wait_for_timeout(600)
    s = page.evaluate(state)
    check("tap: scrolled to the bottom", abs(s["top"] - s["end"]) < 5, s)
    check("tap: button and badge hidden", not s["jv"] and not s["nv"], s)
    ctx.close()
print("failed", len(fails))
sys.exit(1 if fails else 0)
