#!/usr/bin/env python3
"""test_approval_safari_link.py [BASE_URL OUT_DIR] (#4502, part of #1728):
in the iOS home-screen app (navigator.standalone) each waiting
approval gets "Open in Safari" (x-safari-https:// link) and "Copy link";
other browsers keep the plain "Approve: NAME" button. Static checks run
anywhere (the local-tests .conf runs only these); the browser part
runs when BASE_URL OUT_DIR are given. #4517: a refused clipboard write
falls back to copyText's execCommand path, so the button never stays
on "Copy link".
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


check("standalone test uses navigator.standalone", "if(navigator.standalone){" in src)
check("href swaps https for x-safari-https", 'a.href=w.url.replace(/^https:\\/\\//,"x-safari-https://")' in src)
check("copy writes the plain run url via copyText", "copyText(w.url," in src)
check("copy shows copied or copy failed", 'c.textContent=k?"copied":"copy failed"' in src)
check("copyText falls back on a refused write", ".writeText(t).then(ok,old)" in src and "function copyText(t,s)" in src)
check("plain button kept", 'el("button","yes","Approve: "+w.name)' in src)
check("help names GitHub Mobile", "GitHub Mobile" in src)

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
RUNS = [{"name": "deploy 1", "url": "https://example.test/run/1"}]
with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
         else p.chromium.launch(channel="chrome"))
    for standalone in (True, False):
        ctx = b.new_context(viewport={"width": 375, "height": 844}, locale="en-US")
        if standalone:
            ctx.grant_permissions(["clipboard-read", "clipboard-write"], origin=base)
        ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
        if standalone:
            ctx.add_init_script("Object.defineProperty(navigator,'standalone',{get:()=>true})")
        page = ctx.new_page()
        page.route("**/api/approvals", lambda r: r.fulfill(json=RUNS))
        page.goto(base + "/")
        page.wait_for_selector("#approve button")
        tag = "standalone" if standalone else "browser"
        if standalone:
            a = page.query_selector("#approve a")
            check("standalone: Open in Safari link", a is not None and "Open in Safari" in a.inner_text())
            check("standalone: href x-safari-https", a.get_attribute("href") == "x-safari-https://example.test/run/1", a.get_attribute("href"))
            btn = page.query_selector("#approve button")
            check("standalone: Copy link button", btn.inner_text() == "Copy link", btn.inner_text())
            check("standalone: help names GitHub Mobile", "GitHub Mobile" in page.inner_text("#approve"))
            btn.click()
            check("standalone: Copy shows copied", page.wait_for_function("() => document.querySelector('#approve button').textContent=='copied'") is not None)
            # #4517: a refused clipboard write still ends on a result label
            page.evaluate("navigator.clipboard.writeText=function(){return Promise.reject(new Error('denied'))};document.querySelector('#approve button').textContent='Copy link'")
            btn.click()
            check("standalone: refused clipboard still answers", page.wait_for_function("() => ['copied','copy failed'].includes(document.querySelector('#approve button').textContent)") is not None)
        else:
            check("browser: plain Approve button, no link",
                  page.query_selector("#approve a") is None and page.inner_text("#approve button") == "Approve: deploy 1")
            # #4517: the non-standalone button still opens the https run url
            page.evaluate("window.__o=null;window.open=function(u){window.__o=u}")
            page.click("#approve button")
            got = page.evaluate("window.__o")
            check("browser: button opens the https url", got == "https://example.test/run/1", got)
        page.screenshot(path=os.path.join(sys.argv[2], "4502-approve-%s.png" % tag))
        ctx.close()
    b.close()
print("failed", len(fails))
sys.exit(1 if fails else 0)
