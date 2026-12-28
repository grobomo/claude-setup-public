#!/usr/bin/env python3
"""test_chat_clear_button.py [BASE_URL OUT_DIR] (#3796, part of #1728):
a small gray clear x at the lower right inside the chat box, shown only
while the box holds text; one tap empties the box.

Static checks run anywhere (pre-push, tools/run-mutation). The browser
part (Playwright, 375 px wide) runs when BASE_URL OUT_DIR are given
(take-screenshots.sh / tools/check-comms-app-browser pass them).
PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import os, re, sys

H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


check("x button inside the box wrapper, after the textarea",
      re.search(r'<div id="qbox"><textarea id="q"[^>]*></textarea><button id="qclear" type="button" aria-label="Clear"', src) is not None)
check("hide-when-empty rule", "#q:placeholder-shown~#qclear{display:none}" in src)
check("x is 44x44 at the lower right",
      re.search(r"#qclear\{position:absolute;right:[^;]+;bottom:[^;]+;width:44px;height:44px", src) is not None)
check("x is gray (muted token)", re.search(r"#qclear\{[^}]*color:var\(--muted\)", src) is not None)
check("tap empties the box", '$("qclear").onclick=function(){$("q").value="";' in src)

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
GEO = ("(()=>{const x=document.getElementById('qclear'),q=document.getElementById('q'),"
       "a=x.getBoundingClientRect(),b=q.getBoundingClientRect(),s=getComputedStyle(x);"
       "return {vis:s.display!=='none'&&a.width>0,w:a.width,h:a.height,l:a.left,r:a.right,t:a.top,"
       "bt:a.bottom,ql:b.left,qr:b.right,qt:b.top,qb:b.bottom,c:s.color}})()")
with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
         else p.chromium.launch(channel="chrome"))
    ctx = b.new_context(viewport={"width": 375, "height": 844}, locale="en-US")
    ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
    page = ctx.new_page()
    page.goto(base + "/chat")
    page.wait_for_selector("#q")
    page.fill("#q", "")
    check("empty box: no x", not page.evaluate(GEO)["vis"], page.evaluate(GEO))
    page.click("#q")
    page.keyboard.type("hello")
    r = page.evaluate(GEO)
    check("typed: x shows", r["vis"], r)
    check("x is >= 44x44", r["w"] >= 44 and r["h"] >= 44, r)
    check("x inside the box", r["l"] >= r["ql"] and r["r"] <= r["qr"] + 0.5
          and r["t"] >= r["qt"] and r["bt"] <= r["qb"] + 0.5, r)
    check("x at the lower right", r["r"] > r["qr"] - 12 and r["bt"] > r["qb"] - 12, r)
    m = re.match(r"rgba?\((\d+), (\d+), (\d+)", r["c"])
    check("x is gray", m is not None and max(map(int, m.groups())) - min(map(int, m.groups())) < 40, r["c"])
    page.screenshot(path=os.path.join(sys.argv[2], "3796-chat-clear.png"))
    page.click("#qclear")
    check("one tap: box empty", page.input_value("#q") == "", page.input_value("#q"))
    check("one tap: no x", not page.evaluate(GEO)["vis"], page.evaluate(GEO))
    check("one tap: box keeps focus", page.evaluate("document.activeElement.id") == "q")
    b.close()
print("failed", len(fails))
sys.exit(1 if fails else 0)
