#!/usr/bin/env python3
"""test_chat_enter_newline.py BASE_URL OUT_DIR (#3528): in the chat
box Enter adds a new line; only the Send button sends. Each message
has a stable id and a link that scrolls to it.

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
check("link handler uses window.history (history() is shadowed)", 'window.history.replaceState(null,"","#"+d.id)' in src)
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
    page.evaluate("document.getElementById('chatlog').insertAdjacentHTML('afterbegin',"
                  "'<div style=\"height:3000px\"></div>')")
    page.evaluate("window.scrollTo(0,0)")
    page.click("#m2 a.mlink")
    page.wait_for_timeout(400)
    top = page.evaluate("document.getElementById('m2').getBoundingClientRect().top")
    check("link scrolls to the message", 0 <= top < 700 and page.url.endswith("#m2"), (top, page.url))
    ctx.close()
print("failed", len(fails))
sys.exit(1 if fails else 0)
