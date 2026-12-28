#!/usr/bin/env python3
"""test_chat_search.py [BASE_URL OUT_DIR] (#3804, part of #1728): a
magnifier button in the chat header opens a case-insensitive plain-text
search over the chat (restored history too): highlights, "N of M",
next and previous buttons that wrap, 44 px+ buttons at 375 px.

Static checks run anywhere (pre-push, tools/run-mutation). The browser
part (Playwright) runs when BASE_URL OUT_DIR are given.
PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import os, re, sys

H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = []
SID = "123e4567-e89b-12d3-a456-426614174000"


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


check("magnifier button in the chat header", 'id="csearch" type="button"' in src)
check("search compares lower case", "lo.indexOf(q)" in src and "toLowerCase()" in src)
check("hits are wrapped in a highlight mark", 'm.className="hit"' in src)
check("next and previous wrap", "(CUR+d+HITS.length)%HITS.length" in src)
check("buttons are 44 px",
      re.search(r"#csearch,#csp,#csnx\{min-width:44px;min-height:44px", src) is not None)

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
HIST = {"turns": [{"q": "what is the Needle word", "a": "plain answer", "ts": 1, "at": "10:00"}]}
UPD = {"events": [{"text": "update one has a needle", "ts": 2, "at": "10:01"},
                  {"text": "filler " * 80 + "\n" * 30, "ts": 3, "at": "10:02"},
                  {"text": "last NEEDLE here", "ts": 4, "at": "10:03"}]}
STATE = ("(()=>{const r=e=>{const b=document.getElementById(e).getBoundingClientRect();return [b.width,b.height]};"
         "const m=[...document.querySelectorAll('#chatlog mark.hit')];"
         "return {n:document.getElementById('csn').textContent,marks:m.length,"
         "cur:m.filter(x=>x.classList.contains('cur')).length,"
         "curtop:(m.find(x=>x.classList.contains('cur'))||{getBoundingClientRect:()=>({top:-1})}).getBoundingClientRect().top,"
         "vh:innerHeight,s:r('csearch'),p:r('csp'),x:r('csnx')}})()")
with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
         else p.chromium.launch(channel="chrome"))
    ctx = b.new_context(viewport={"width": 375, "height": 844}, locale="en-US")
    ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
    page = ctx.new_page()
    page.add_init_script("localStorage.setItem('sid','%s')" % SID)
    page.route("**/api/chat/history/*", lambda r: r.fulfill(json=HIST))
    page.route("**/api/chat/updates/*", lambda r: r.fulfill(json=UPD))
    page.goto(base + "/chat")
    page.wait_for_selector("#chatlog .c.update >> nth=2")
    check("search bar starts closed", page.evaluate("document.getElementById('csbar').hidden"))
    page.click("#csearch")
    check("magnifier opens the bar", not page.evaluate("document.getElementById('csbar').hidden"))
    page.fill("#csq", "NEEDLE")
    s = page.evaluate(STATE)
    check("upper case word: '1 of 3', 3 highlighted", s["n"] == "1 of 3" and s["marks"] == 3 and s["cur"] == 1, s)
    check("one hit is in restored history (the first turn)",
          page.evaluate("document.querySelector('#chatlog .c.user mark.hit')!==null"))
    check("buttons >= 44 px at 375 px wide",
          all(v >= 44 for k in ("s", "p", "x") for v in s[k]), s)
    page.click("#csnx")
    s = page.evaluate(STATE)
    check("next: '2 of 3', hit 2 in view", s["n"] == "2 of 3" and 0 <= s["curtop"] < s["vh"], s)
    page.click("#csnx")
    page.click("#csnx")
    check("next from 3 wraps to '1 of 3'", page.evaluate(STATE)["n"] == "1 of 3")
    page.click("#csp")
    check("previous from '1 of 3' wraps to '3 of 3'", page.evaluate(STATE)["n"] == "3 of 3")
    page.screenshot(path=os.path.join(sys.argv[2], "3804-chat-search.png"))
    page.fill("#csq", "")
    s = page.evaluate(STATE)
    check("clearing the field removes every highlight", s["marks"] == 0, s)
    check("message text is intact after clearing",
          "last NEEDLE here" in page.evaluate("document.getElementById('chatlog').textContent"))
    ctx.close()
print("failed", len(fails))
sys.exit(1 if fails else 0)
