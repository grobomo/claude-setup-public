#!/usr/bin/env python3
"""test_chat_enter_newline.py BASE_URL OUT_DIR (#3528): in the chat
box Enter adds a new line; only the Send button sends. Each message
has a stable id; no visible 'link' anchor (#3682); a URL ending
in #mN scrolls to that message after the messages load.

Browser test (Playwright), run like test_chat_jump_button.py. The
static part runs anywhere. FAIL lines and "failed N"; exit 1 on fail.
"""
import os, sys
H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


check("no Enter-sends handler on the chat box", '$("q").onkeydown' not in src)
check("no .mlink style rule", ".mlink" not in src)
check("no mlink anchor made", '"mlink"' not in src and 'textContent="link"' not in src)
check("a #mN URL scrolls after load", "location.hash.slice(1));if(h)h.scrollIntoView()" in src)
check("messages get a stable id", 'd.id="m"+(++MN)' in src)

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

base = sys.argv[1]
posts = []


def fake_chat(route):
    posts.append(route.request.post_data)
    route.fulfill(status=200, content_type="application/json",
                  body='{"answer":"reply one","sid":"00000000-0000-0000-0000-000000000001"}')


with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
         else p.chromium.launch(channel="chrome"))
    ctx = b.new_context(viewport={"width": 375, "height": 700}, locale="en-US")
    ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
    page = ctx.new_page()
    page.route("**/api/chat", fake_chat)
    page.route("**/api/chat/history/**", lambda r: r.fulfill(
        status=200, content_type="application/json", body='{"turns":[]}'))
    page.route("**/api/chat/updates/**", lambda r: r.fulfill(
        status=200, content_type="application/json", body='{"events":[]}'))
    page.goto(base + "/chat")
    page.wait_for_selector("#q")
    page.click("#q")
    page.keyboard.type("hello")
    page.keyboard.press("Enter")
    page.wait_for_timeout(500)
    v = page.input_value("#q")
    check("Enter adds a new line, nothing sent",
          v == "hello\n" and not posts and page.locator("#chatlog .c").count() == 0, (v, posts))
    page.keyboard.type("two")
    page.keyboard.press("Enter")
    page.keyboard.type("three")
    v = page.input_value("#q")
    h = page.evaluate("(()=>{const q=document.getElementById('q');"
                      "return [q.clientHeight,parseFloat(getComputedStyle(q).lineHeight)||20]})()")
    check("three lines stay in the box", v == "hello\ntwo\nthree", v)
    check("box is taller than one line", h[0] > h[1] * 1.5, h)
    page.click("#qsend")
    page.wait_for_selector("#chatlog .c.claude")
    check("Send sends exactly one message", len(posts) == 1 and "hello" in posts[0], posts)
    n = page.locator("#chatlog .c.user").count()
    check("one user message shown", n == 1, n)
    ids = page.evaluate("[...document.querySelectorAll('#chatlog .c')].map(e=>e.id)")
    check("each message has a stable id", ids == ["m1", "m2"], ids)
    bad = page.evaluate("[...document.querySelectorAll('#chatlog *')]"
                        ".filter(e=>e.matches('a.mlink')||e.textContent.trim()=='link').length")
    check("no visible link anchor in the chat", bad == 0, bad)
    turns = ",".join('{"q":"question %d","a":"%s","ts":%d}' % (i, "answer " * 40, i + 1)
                     for i in range(20))
    p2 = ctx.new_page()
    p2.add_init_script("localStorage.setItem('sid','00000000-0000-0000-0000-000000000002')")
    p2.route("**/api/chat/history/**", lambda r: r.fulfill(
        status=200, content_type="application/json", body='{"turns":[%s]}' % turns))
    p2.route("**/api/chat/updates/**", lambda r: r.fulfill(
        status=200, content_type="application/json", body='{"events":[]}'))
    p2.goto(base + "/chat#m2")
    p2.wait_for_selector("#m40")
    p2.wait_for_timeout(400)
    top = p2.evaluate("document.getElementById('m2').getBoundingClientRect().top")
    # scrollIntoView can land a subpixel above 0 (CI got -0.015625)
    check("a #m2 URL scrolls m2 into view after load", -2 <= top < 700, top)
    ctx.close()
print("failed", len(fails))
sys.exit(1 if fails else 0)
