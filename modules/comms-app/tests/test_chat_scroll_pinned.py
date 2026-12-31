#!/usr/bin/env python3
"""test_chat_scroll_pinned.py [BASE_URL OUT_DIR] (#4525): on the
receptionist chat screen only the conversation (#chatlog) scrolls. Its
bottom edge is at or above the top of the send area (#cfoot), which stays
in view, and the page itself does not scroll, so no scroll bar runs beside
the send box. Same flex pattern as #3993. Phone size 390x844.

The text checks run anywhere; the browser part (Playwright) needs BASE_URL
OUT_DIR (take-screenshots.sh, or tools/check-comms-app-browser --run).
FAIL lines and "failed N"; exit 1 on any failure.
"""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


check("chat body is a flex column that does not scroll",
      re.search(r"body\.chat\{[^}]*display:flex;flex-direction:column;overflow:hidden", src) is not None)
check("#chatlog is the scroller (min-height 0, overflow-y auto)",
      re.search(r"body\.chat>#chatlog\{[^}]*min-height:0;overflow-y:auto", src) is not None)
check("other chat parts do not shrink", "body.chat>*{flex:none}" in src)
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

JS = """(()=>{const R=e=>e.getBoundingClientRect(),l=document.getElementById('chatlog'),
 f=document.getElementById('cfoot'),de=document.scrollingElement;
 return {over:l.scrollHeight>l.clientHeight+50,lb:R(l).bottom,ft:R(f).top,fb:R(f).bottom,
  vh:innerHeight,docscroll:de.scrollHeight>de.clientHeight+1,
  foot:getComputedStyle(l).overflowY}})()"""
with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
         else p.chromium.launch(channel="chrome"))
    ctx = b.new_context(viewport={"width": 390, "height": 844}, locale="en-US")
    ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
    page = ctx.new_page()
    page.goto(sys.argv[1] + "/chat")
    page.wait_for_selector("#chatlog")
    page.evaluate("""(()=>{const l=document.getElementById('chatlog');
      for(let i=0;i<60;i++){const d=document.createElement('div');d.className='m';
      d.textContent='filler message '+i+' with some more words to fill the line';l.appendChild(d)}
      l.scrollTop=l.scrollHeight})()""")
    page.wait_for_timeout(300)
    s = page.evaluate(JS)
    page.screenshot(path=os.path.join(sys.argv[2], "4525-chat-scroll.png"))
    check("the conversation overflows (scrolls)", s["over"], s)
    check("conversation bottom is at or above the send area top", s["lb"] <= s["ft"] + 1, s)
    check("send area is fully on screen", s["fb"] <= s["vh"] + 1, s)
    check("the document does not scroll", not s["docscroll"], s)
    ctx.close()
print("failed", len(fails))
sys.exit(1 if fails else 0)
