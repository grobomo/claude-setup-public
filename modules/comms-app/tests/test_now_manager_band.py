#!/usr/bin/env python3
"""test_now_manager_band.py [BASE_URL OUT_DIR] (#4499): the Now section
lists manager cards first, one thin divider, then worker cards. Each
group keeps its order. No manager cards or no worker cards: no divider.

Static part always runs; the browser part (Playwright, 390x844) runs
when BASE_URL and OUT_DIR are given (tools/check-comms-app-browser
--run THIS_FILE DIR). Prints PASS/FAIL and "failed N"; exit 1 on fail.
"""
import copy, os, sys
H = os.path.dirname(os.path.abspath(__file__))
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
check("server flags manager cards (mg)", '"mg": s == "Now"' in src)
check("page draws the divider only for two groups",
      "if(m.length&&o.length)" in src)
if len(sys.argv) < 3:
    print("browser part: skipped (no BASE_URL OUT_DIR)")
    print("failed", len(fails))
    sys.exit(1 if fails else 0)
from playwright.sync_api import sync_playwright

BASE = dict(title="t", status="Now", grp="", lc=0, p=1, new=False, pin=False,
            w="", z="", y="", b="", q=False, mg=False)


def rows(spec):  # spec: list of (number, worker, is_manager)
    return [dict(BASE, n=n, ref="r#%d" % n, title="card %d" % n, w=w, mg=m)
            for n, w, m in spec]


def handler(d):  # Playwright passes (route, request)
    return lambda route, *a: route.fulfill(json=copy.deepcopy(d))


JS = """(()=>[...document.querySelectorAll('#nowl > li:not(.grp), #nowl > .nowdiv')]
 .map(e=>e.classList.contains('nowdiv')?'--':e.dataset.n)
 .join(','))()"""
CASES = [
    ("both groups: manager first, one divider",
     [(11, "claude2", False), (12, "claude", True), (13, "claude3", False),
      (14, "", True)], "12,14,--,11,13"),
    ("only workers: no divider", [(11, "claude2", False), (13, "claude3", False)], "11,13"),
    ("only manager: no divider", [(12, "claude", True), (14, "", True)], "12,14"),
]
with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
         else p.chromium.launch(channel="chrome"))
    for k, (name, spec, want) in enumerate(CASES):
        ctx = b.new_context(viewport={"width": 390, "height": 844}, locale="en-US")
        ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
        page = ctx.new_page()
        data = rows(spec)
        page.route("**/api/list*", handler(data))
        page.goto(sys.argv[1] + "/")
        page.wait_for_selector("#nowl li:not(.grp)")
        page.wait_for_timeout(500)
        got = page.evaluate(JS)
        check(name, got == want, got)
        page.screenshot(path=os.path.join(sys.argv[2], "4499-now-band-%d.png" % k))
        ctx.close()
print("failed", len(fails))
sys.exit(1 if fails else 0)
