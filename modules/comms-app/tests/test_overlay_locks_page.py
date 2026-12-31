#!/usr/bin/env python3
"""test_overlay_locks_page.py [BASE_URL OUT_DIR] (#4521): an overlay never
scrolls the page behind it. All four overlays (detail sheet, settings,
new issue, chat panel) use the one shared lockPage/unlockPage pair.
Browser part (Playwright, 390x844) needs BASE_URL OUT_DIR: open chat,
wheel-scroll past its end, close it: scrollY unchanged; chat opened over
the detail sheet then closed: body still locked. FAIL lines, "failed N".
"""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


for k in ("sheet", "settings", "new", "chat"):
    check("overlay %s locks and unlocks via the shared pair" % k,
          re.search(r'(?<![a-z])lockPage\("%s"\)' % k, src) is not None
          and 'unlockPage("%s")' % k in src)
check("no overlay adds the lock class by hand",
      len(re.findall(r'classList\.(add|remove)\("lock"\)', src)) == 4)  # 2 add/remove in each LOCK copy
check("chat panel contains overscroll", "#chatpanel{overscroll-behavior:contain}" in src)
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
with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
         else p.chromium.launch(channel="chrome"))
    ctx = b.new_context(viewport={"width": 390, "height": 844}, locale="en-US")
    ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
    page = ctx.new_page()
    for pat, body in (("**/api/chat/history/**", '{"turns":[]}'), ("**/api/chat/updates/**", '{"events":[]}')):
        page.route(pat, lambda r, body=body: r.fulfill(status=200, content_type="application/json", body=body))
    page.goto(sys.argv[1] + "/")
    page.wait_for_selector("#chattab")
    page.evaluate("var d=document.createElement('div');d.style.height='3000px';document.body.appendChild(d);scrollTo(0,300)")
    page.evaluate("window.scrollY")
    y0 = page.evaluate("scrollY")
    check("page is scrolled before the test", y0 > 100, y0)
    page.click("#chattab")
    page.wait_for_selector("#chatpanel", state="visible")
    check("open chat locks the page", page.evaluate("document.body.classList.contains('lock')"))
    page.screenshot(path=os.path.join(sys.argv[2], "4521-chat-open.png"))
    page.mouse.move(195, 400)
    for _ in range(5):
        page.mouse.wheel(0, 2000)
    page.click("#chatpanel .cpmin, #cpmin")
    check("close chat unlocks", not page.evaluate("document.body.classList.contains('lock')"))
    y1 = page.evaluate("scrollY")
    check("list scrollY unchanged after chat closes", y1 == y0, (y0, y1))
    page.evaluate("lockPage('sheet')")
    page.evaluate("window.chatAbout ? window.chatAbout(1,'x') : document.getElementById('chattab').click()")
    page.wait_for_selector("#chatpanel", state="visible")
    page.click("#cpmin")
    check("chat closed over the sheet: body still locked", page.evaluate("document.body.classList.contains('lock')"))
    page.evaluate("unlockPage('sheet')")
    check("sheet closed: scroll restored", page.evaluate("scrollY") == y0, page.evaluate("scrollY"))
    b.close()
print("failed", len(fails))
sys.exit(1 if fails else 0)
