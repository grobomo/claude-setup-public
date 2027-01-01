#!/usr/bin/env python3
"""test_case_summarize_phone.py [BASE_URL OUT_DIR] (#3843, part of #1728):
at phone size a long case title wraps to many lines; the Summarize
button must stay in view and tappable (the header used to cap at 20vh
and clip it; now only the title scrolls, capped at 30vh).

Static part runs anywhere (tools/run-mutation can catch a regression).
Browser part (Playwright, 390x844): open a case with a 5 line title,
#sumb is inside the viewport and elementFromPoint at its center is
the button; a tap shows the range menu. FAIL lines and "failed N".
"""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, "lib"))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


check("header has no height cap that can clip the button row",
      re.search(r"#box>#head\{[^}]*max-height", src) is None)
check("only the title is capped (clamp, scrolls when open)",
      "#box>#head h2.open{display:block;max-height:30vh;overflow-y:auto}" in src and "-webkit-line-clamp:2" in src)


def done():
    print("failed", len(fails))
    sys.exit(1 if fails else 0)


if len(sys.argv) < 3:
    print("browser part: no BASE_URL OUT_DIR given, skipped")
    done()
try:
    from playwright.sync_api import sync_playwright
except ImportError:
    print("SKIP browser part: playwright not installed")
    done()
from issue_route import route_issue, watch_issue_requests  # noqa: E402


def wait_js(page, expr, tries=60):
    for _ in range(tries):  # the app's CSP blocks wait_for_function (#120)
        if page.evaluate(expr):
            return
        page.wait_for_timeout(250)
    raise AssertionError("timeout waiting for: " + expr)


base = sys.argv[1]
LONG = " ".join(["Plan the long wrapping title words"] * 9)


def edit(d):
    d["title"] = LONG


with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
         else p.chromium.launch(channel="chrome"))
    ctx = b.new_context(viewport={"width": 390, "height": 844}, locale="en-US")
    ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
    page = ctx.new_page()
    watch_issue_requests(page)
    page.goto(base + "/")
    page.wait_for_selector("#list li")
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#comments .c")
    route_issue(page, base, 2, edit)
    wait_js(page, "document.getElementById('title').textContent.indexOf('Plan the long')>=0")
    wait_js(page, "!document.getElementById('sumb').hidden")
    # real line height: a one-line probe with the title's font, not
    # parseFloat(lineHeight), which is NaN for "normal" (#3855)
    lines = page.evaluate("(()=>{const h=document.getElementById('title');"
                          "const p=document.createElement('span');p.textContent='x';"
                          "p.style.cssText='position:absolute;visibility:hidden;width:auto;white-space:nowrap';"
                          "h.appendChild(p);const lh=p.getBoundingClientRect().height;p.remove();"
                          "return lh>0?Math.round(h.getBoundingClientRect().height/lh):0})()")
    check("title is clamped to 2 lines (card text keeps the room)", lines == 2, lines)
    r = page.evaluate("(()=>{const b=document.getElementById('sumb').getBoundingClientRect();"
                      "const x=b.left+b.width/2,y=b.top+b.height/2;const e=document.elementFromPoint(x,y);"
                      "return {t:b.top,b:b.bottom,l:b.left,r:b.right,vh:innerHeight,vw:innerWidth,hit:!!e&&e.id=='sumb'}})()")
    check("Summarize inside the viewport",
          r["t"] >= 0 and r["b"] <= r["vh"] and r["l"] >= 0 and r["r"] <= r["vw"], r)
    check("Summarize is what a tap at its center hits", r["hit"], r)
    page.screenshot(path=os.path.join(sys.argv[2], "3843-summarize-phone.png"))
    page.click("#sumb")
    n = page.eval_on_selector_all("#sumout .smenu button", "e=>e.length")
    check("tap shows the range menu", n == 4, n)
    ctx.close()
done()
