#!/usr/bin/env python3
"""shot_refusal_retry.py BASE_URL OUTDIR (#5121): 390 px screenshot of
the chat after a refused EDIT. /api/chat answers with what
serve-comms-app.py returns when the EDIT and its retry are both
refused (test_refusal_retry_server.py proves that answer). Run with
tools/check-comms-app-browser --run THIS DIR. Exit 1 if the raw
server line shows or the plain sentence is missing."""
import os, sys
from playwright.sync_api import sync_playwright
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import refusal_retry as rr
base, out = sys.argv[1], sys.argv[2]
with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"])
         if os.environ.get("PW_CDP_URL") else p.chromium.launch())
    page = b.new_context(viewport={"width": 390, "height": 844}).new_page()
    page.route("**/api/chat", lambda r: r.fulfill(json={
        "answer": rr.FALLBACK, "sid": "", "routed": "", "fresh": False}))
    page.goto(base + "/chat")
    page.wait_for_selector("#q")
    page.fill("#q", "change item 11443 to say: new text")
    page.click("#qsend")
    page.wait_for_selector("#chatlog .claude")
    txt = page.inner_text("#chatlog")
    page.screenshot(path=os.path.join(out, "5121-refused-edit-390.png"))
    bad = "I did not" in txt or rr.FALLBACK not in txt
    print(("FAIL" if bad else "PASS") + "  refused EDIT: plain sentence only")
    sys.exit(1 if bad else 0)
