#!/usr/bin/env python3
"""test_wiki_header_behavior.py (#4811): run the wiki's header.js in
a real browser against the sample-data app and check what the user
taps does the right thing, at 375x844:
- refresh reloads the wiki page; + goes to the app root; the chat
  icon goes to /chat;
- the wiki's status row shows the same live usage text as the list's.
Also writes phone pictures shot-375-list.png, shot-375-chat.png,
shot-375-wiki.png to OUT.

Run: tools/check-comms-app-browser --run THIS_FILE DIR
(python3 -B THIS_FILE BASE_URL OUT inside the browser sandbox).
Without Playwright it prints a skip line and exits 0.
"""
import atexit, mimetypes, os, shutil, subprocess, sys, tempfile
from urllib.parse import urlparse

FAILS = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name
          + ("" if ok or got is None else f"  (got {got!r})"))
    if not ok:
        FAILS.append(name)


if len(sys.argv) < 3:
    print("SKIP  browser part: no BASE_URL OUT (run it through "
          "tools/check-comms-app-browser --run, or take-screenshots.sh)")
    sys.exit(0)
base, out = sys.argv[1].rstrip("/"), sys.argv[2]
try:
    from playwright.sync_api import sync_playwright
except ImportError:
    print("SKIP  browser part: no Playwright (run it through "
          "tools/check-comms-app-browser --run)")
    sys.exit(0)

try:
    import markdown  # noqa: F401  the wiki renderer's one dependency
except ImportError:
    print("SKIP  browser part: python markdown not installed (no wiki)")
    sys.exit(0)

here = os.path.dirname(os.path.abspath(__file__))
wv = os.path.join(here, "..", "..", "wiki-viewer")
src, site = tempfile.mkdtemp(), tempfile.mkdtemp()
atexit.register(shutil.rmtree, src, True)
atexit.register(shutil.rmtree, site, True)
open(os.path.join(src, "README.md"), "w").write("# R\n\n[a](a.md)\n")
open(os.path.join(src, "a.md"), "w").write("# A\n\nhi\n")
r = subprocess.run([sys.executable, os.path.join(wv, "render-wiki-as-html.py"),
                    src, site], capture_output=True, text=True)
check("wiki renders", r.returncode == 0, r.stderr[-300:])


def wiki_route(route):
    rel = urlparse(route.request.url).path.split("/wiki/", 1)[1] or "index.html"
    f = os.path.join(site, rel)
    if not os.path.isfile(f):
        return route.fulfill(status=404, body="no")
    route.fulfill(path=f, content_type=mimetypes.guess_type(f)[0] or "text/plain")


with sync_playwright() as p:
    # #670: PW_CDP_URL = the sandbox's Chromium; CI launches Chrome
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"])
         if os.environ.get("PW_CDP_URL") else p.chromium.launch(channel="chrome"))
    ctx = b.new_context(viewport={"width": 375, "height": 844}, locale="en-US")
    pg = ctx.new_page()
    errs = []
    pg.on("pageerror", lambda e: errs.append(str(e)))
    pg.route("**/wiki/**", wiki_route)
    W = base + "/wiki/a.html"

    def tap(sel):
        """Click sel on the wiki page; the URL after the navigation,
        or "no navigation" (a mutant that wires nothing)."""
        pg.goto(W)
        pg.wait_for_selector(sel)
        pg.evaluate("window.__mark = 1")
        try:
            with pg.expect_navigation(timeout=5000):
                pg.click(sel)
        except Exception:  # noqa: BLE001 - a FAIL line, not a crash
            return "no navigation"
        return pg.url if pg.evaluate("window.__mark") is None else "same page"

    # the list: its status row text, the reference for the wiki
    pg.goto(base + "/")
    pg.wait_for_selector("#list li")
    pg.wait_for_function("document.querySelector('#usage .ut')")
    lut = pg.inner_text("#usage .ut")
    pg.wait_for_timeout(300)
    pg.screenshot(path=os.path.join(out, "shot-375-list.png"))
    pg.goto(base + "/chat")
    pg.wait_for_timeout(800)
    pg.screenshot(path=os.path.join(out, "shot-375-chat.png"))

    pg.goto(W)
    pg.wait_for_selector("#chattab")
    try:
        pg.wait_for_function("document.querySelector('#usage .ut')", timeout=5000)
        wut = pg.inner_text("#usage .ut")
    except Exception as e:  # noqa: BLE001 - report, do not crash
        wut = f"no row: {e}"[:80]
    check("wiki status row = list status row (api/usage)",
          wut == lut and lut != "", (wut, lut))
    pg.wait_for_timeout(300)
    pg.screenshot(path=os.path.join(out, "shot-375-wiki.png"))

    u = tap("#refresh")
    check("refresh reloads the wiki page", u == W, u)
    u = tap("#new")
    check("+ goes to the app root", urlparse(u).path == "/", u)
    u = tap("#chattab")
    check("chat icon goes to /chat", urlparse(u).path == "/chat", u)
    check("no page errors", not errs, errs[:3])
    b.close()

print("failed", len(FAILS))
sys.exit(1 if FAILS else 0)
