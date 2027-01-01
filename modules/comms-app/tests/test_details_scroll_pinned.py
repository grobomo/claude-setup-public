#!/usr/bin/env python3
"""test_details_scroll_pinned.py BASE_URL OUT_DIR (#3993): in the issue
details view only the conversation scrolls. Its bottom edge is at or
above the top of the button bar, and the page itself does not scroll,
so no scroll bar runs next to the buttons. Phone size 390x844.

Browser test (Playwright), run by take-screenshots.sh or
tools/check-comms-app-browser --run THIS_FILE DIR. FAIL lines and
"failed N"; exit 1 on any failure.
"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
import re
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


# Static part: runs anywhere, so the pre-push tests catch a regression.
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "serve-comms-app.py")).read()
check("comments sit inside the #scr scroller",
      '<div id="scr"><div id="mwork"></div><div id="comments"></div></div><div id="ask">' in src)
check("#box does not scroll", re.search(r"#box\{[^}]*overflow:hidden", src) is not None)
check("#scr is the only scroll box (min-height 0, overflow-y auto)",
      re.search(r"#box>#scr\{[^}]*min-height:0;overflow-y:auto", src) is not None)
if len(sys.argv) < 3:
    print("browser part: no BASE_URL OUT_DIR given, skipped")
    print("failed", len(fails))
    sys.exit(1 if fails else 0)
from playwright.sync_api import sync_playwright
from issue_route import route_issue, watch_issue_requests


def edit(d):
    for i in range(30):
        d["comments"].append({"who": "claude", "author": "claude", "id": 7000 + i,
                              "at": "2026-01-03T00:00:00Z", "re": {}, "url": "",
                              "body": "filler message %d\n\nmore text\n\nmore text" % i})
    d["total"] = len(d["comments"])


JS = """(()=>{
 const R=e=>e.getBoundingClientRect(), box=document.getElementById('box');
 // the scrolling element: the deepest-needed one that really overflows
 const sc=[...box.querySelectorAll('*'),box].filter(e=>{const o=getComputedStyle(e).overflowY;
   return (o=='auto'||o=='scroll')&&e.scrollHeight>e.clientHeight+50})[0];
 const bar=[...document.querySelectorAll('#ask,#foot')].filter(e=>R(e).height>0);
 const bt=Math.min(...bar.map(e=>R(e).top));
 const de=document.scrollingElement;
 return {sc:sc?sc.id:null, scb:sc?R(sc).bottom:null, bt:bt,
  boxscroll:box.scrollHeight>box.clientHeight+1,
  docscroll:de.scrollHeight>de.clientHeight+1}})()"""

with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
         else p.chromium.launch(channel="chrome"))
    ctx = b.new_context(viewport={"width": 390, "height": 844}, locale="en-US")
    ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
    page = ctx.new_page()
    watch_issue_requests(page)
    page.goto(sys.argv[1] + "/")
    page.wait_for_selector("#list li")
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#comments .c")
    route_issue(page, sys.argv[1], 2, edit)
    for _ in range(60):
        if page.evaluate("document.querySelectorAll('#comments .c').length>=30"):
            break
        page.wait_for_timeout(250)
    page.wait_for_timeout(500)
    s = page.evaluate(JS)
    page.screenshot(path=os.path.join(sys.argv[2], "3993-details-scroll.png"))
    check("a conversation element scrolls", s["sc"] is not None, s)
    check("the scroller is not the whole box", s["sc"] != "box", s)
    check("scroller bottom is at or above the button bar top",
          s["sc"] is not None and s["scb"] <= s["bt"] + 1, s)
    check("the box itself does not scroll", not s["boxscroll"], s)
    check("the document does not scroll", not s["docscroll"], s)
    ctx.close()
print("failed", len(fails))
sys.exit(1 if fails else 0)
