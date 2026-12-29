#!/usr/bin/env python3
"""test_chat_about_context.py [BASE_URL OUT_DIR] (#3912): "Chat about
this" sends the case summary as a context block; the question box
stays empty; the receptionist is told how to answer a block.
Static part runs anywhere; browser part (Playwright, 390x844) needs
BASE_URL OUT_DIR. FAIL lines and "failed N"; exit 1 on fail.
"""
import importlib.util, json, os, sys
H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


check("chatAbout does not fill the question box", "x.value=t" not in src)
check("chatAbout hands case number and text to the chat", "window.chatAbout=function(n,t)" in src and "w.ctxsend(n,t)" in src)
check("prompt: first reply asks what they want to know", "What do you want to know about case #N?" in src)
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
r = app.context_block({"case": 7, "text": "SUMTEXT"}, "")
check("context_block: marks it as not typed by the user", "did not type it" in r and "case #7" in r and "SUMTEXT" in r, r)
check("context_block: empty question is flagged", "no question yet" in r, r)
check("context_block: question follows the block", app.context_block({"case": 7, "text": "S"}, "why?").endswith("User question: why?"))
check("context_block: no context -> text unchanged", app.context_block(None, "hi") == "hi" and app.context_block({"case": "x"}, "hi") == "hi")
check("context_block: digit string case kept (#3923)", "case #12" in app.context_block({"case": "12", "text": "S"}, ""))
check("context_block: bool case ignored", app.context_block({"case": True, "text": "S"}, "hi") == "hi")
check("ctxsend sends the case as a number (#3923)", "case:Number(n)" in src)
check("context_block: text capped", len(app.context_block({"case": 1, "text": "a" * 9999}, "")) < 2200)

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
base, out = sys.argv[1], sys.argv[2]
posts = []


def fake_chat(route):
    posts.append(json.loads(route.request.post_data))
    route.fulfill(status=200, content_type="application/json",
                  body='{"answer":"What do you want to know about case #7?","sid":"00000000-0000-0000-0000-000000000001"}')


with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
         else p.chromium.launch(channel="chrome"))
    ctx = b.new_context(viewport={"width": 390, "height": 844}, locale="en-US")
    ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
    page = ctx.new_page()
    page.route("**/api/chat", fake_chat)
    for pat, body in (("**/api/chat/history/**", '{"turns":[]}'), ("**/api/chat/updates/**", '{"events":[]}')):
        page.route(pat, lambda r, body=body: r.fulfill(status=200, content_type="application/json", body=body))
    page.goto(base + "/")
    page.wait_for_function("window.chatAbout")
    page.evaluate("window.chatAbout(7,'(today)\\n- did X')")
    fr = page.frame_locator("iframe.chatframe")
    fr.locator("#ctxblock").wait_for()
    fr.locator(".c.claude").wait_for()
    check("text box is empty", fr.locator("#q").input_value() == "")
    blk = fr.locator("#ctxblock").inner_text()
    check("context block shows the case number and the summary", "Case #7" in blk and "did X" in blk, blk)
    check("reply with the case number is shown", "case #7" in fr.locator(".c.claude").first.inner_text())
    check("one post, with context.case 7 and empty text", len(posts) == 1 and posts[0].get("context", {}).get("case") == 7 and posts[0].get("text") == "", posts)
    page.screenshot(path=os.path.join(out, "chat-about-context.png"))
    b.close()
print("failed", len(fails))
sys.exit(1 if fails else 0)
