#!/usr/bin/env python3
"""test_details_text_room.py BASE_URL OUT_DIR (#4860): on a phone the
details sheet keeps room for the card text, even with the longest
title and four answer buttons. Sizes 375x667 and 390x844. The text
area (#scr) must show at least 8 lines, a long title clamps to 2
lines and opens on tap, and the sheet never clips the send button.

Browser test (Playwright), run by tools/check-comms-app-browser --run
THIS_FILE DIR. FAIL lines and "failed N"; exit 1 on any failure.
"""
import os, re, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "serve-comms-app.py")).read()
check("title clamps to 2 lines", re.search(r"#box>#head h2\{[^}]*-webkit-line-clamp:2", src) is not None)
check("a tap opens the whole title", "#box>#head h2.open" in src)
check("answer buttons are capped at 22vh", re.search(r"#box>#ask\{[^}]*max-height:22vh", src) is not None)
check("answer buttons are compact", re.search(r"#box>#ask button\{[^}]*padding:\.6em", src) is not None)
if len(sys.argv) < 3:
    print("browser part: no BASE_URL OUT_DIR given, skipped")
    print("failed", len(fails))
    sys.exit(1 if fails else 0)
from playwright.sync_api import sync_playwright
from issue_route import route_issue, watch_issue_requests

LONG = ("Very long card title that goes on and on about many things so that it "
        "needs more than five lines on a phone " * 3).strip()


def edit(d):
    d["title"] = LONG
    d["ask"] = ["Yes, go ahead", "Maybe later", "Ask me again tomorrow", "Something else"]
    d["q"] = [1, 2]
    d["comments"] = [{"who": "claude", "author": "claude", "id": 7001, "at": "2026-01-03T00:00:00Z",
                      "re": {}, "url": "", "body": "\n".join("card text line %d" % i for i in range(30))}]
    d["total"] = 1


JS = """(()=>{const R=e=>e.getBoundingClientRect(), s=document.getElementById('scr'),
 c=document.querySelector('#comments .c'), f=document.getElementById('foot'),
 box=document.getElementById('box'), h=document.querySelector('#head h2');
 const lh=parseFloat(getComputedStyle(c).lineHeight)||24;
 return {kids:[...document.querySelectorAll('#head>*,#head #mrow>*')].map(e=>e.id+':'+Math.round(R(e).top)+'+'+Math.round(R(e).height)).join(' '), head:R(document.getElementById('head')).height, ask:R(document.getElementById('ask')).height, foot:R(f).height, text:R(document.getElementById('text')).height, scr:R(s).height, lh:lh, lines:R(s).height/lh, footb:R(f).bottom, boxb:R(box).bottom,
  send:R(document.getElementById('send')).bottom, h2:R(h).height, h2lh:parseFloat(getComputedStyle(h).lineHeight)||20}})()"""

with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
         else p.chromium.launch(channel="chrome"))
    for w, h in ((375, 667), (390, 844)):
        ctx = b.new_context(viewport={"width": w, "height": h}, locale="en-US")
        ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
        page = ctx.new_page()
        watch_issue_requests(page)
        page.goto(sys.argv[1] + "/")
        page.wait_for_selector("#list li")
        page.click("#list li:not(.grp):has-text('needs you')")
        page.wait_for_selector("#comments .c")
        route_issue(page, sys.argv[1], 2, edit)
        for _ in range(120):
            if page.evaluate("document.getElementById('title').textContent.indexOf('Very long')>0"):
                break
            page.wait_for_timeout(250)
        page.wait_for_timeout(500)
        s = page.evaluate(JS)
        page.screenshot(path=os.path.join(sys.argv[2], "4860-details-%dx%d.png" % (w, h)))
        t = "%dx%d " % (w, h)
        check(t + "text area shows at least 8 lines", s["lines"] >= 8, s)
        check(t + "title is at most 2 lines", s["h2"] <= 2 * s["h2lh"] + 4, s)
        check(t + "send button is not clipped", s["send"] <= s["boxb"] + 1, s)
        page.click("#head h2")
        page.wait_for_timeout(200)
        s2 = page.evaluate(JS)
        check(t + "tap on the title opens it", s2["h2"] > s["h2"] + 5, (s["h2"], s2["h2"]))
        ctx.close()
print("failed", len(fails))
sys.exit(1 if fails else 0)
