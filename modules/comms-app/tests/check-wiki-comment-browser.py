#!/usr/bin/env python3
"""check-wiki-comment-browser.py: the wiki comment flow in a real Chromium (#1616).

Run through the browser image:
  tools/check-wiki-comment-browser     (renders a sample wiki, then
                                        tools/check-comms-app-browser --run)
Args from the runner: BASE_URL OUT_DIR (BASE_URL unused: this script starts
its own stub of the two app routes on a free port and uses the REAL
wiki_comments.py for the comment text). Needs the rendered sample in
tests/_wiki-sample (made by the wrapper). Writes phone-width PNGs to OUT_DIR.
Chromium only: iOS Safari / Android need a real phone (see the PR).
Prints PASS/FAIL; exit 1 on any FAIL.
"""
import http.server, json, os, sys, threading
from playwright.sync_api import sync_playwright

H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
import wiki_comments as wc  # noqa: E402
SITE = os.path.join(H, "_wiki-sample")
OUT = sys.argv[2] if len(sys.argv) > 2 else "/tmp"
STORE = []
fails = 0


class Stub(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def send(self, code, body, ctype="application/json"):
        b = body if isinstance(body, bytes) else body.encode()
        self.send_response(code); self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)

    def do_GET(self):
        p = self.path.split("?")[0]
        if p == "/api/wiki-comments":
            return self.send(200, json.dumps({"token": "t", "n": 1616, "comments": wc.parse(STORE, "plan.md")}))
        f = os.path.join(SITE, p[len("/wiki/"):] if p.startswith("/wiki/") else "x")
        if os.path.isfile(f):
            ct = "text/javascript" if f.endswith(".js") else "text/css" if f.endswith(".css") else "text/html"
            return self.send(200, open(f, "rb").read(), ct)
        self.send(404, "{}")

    def do_POST(self):
        d = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        err, c = wc.check(d)
        if err or d.get("token") != "t":
            return self.send(400, json.dumps({"error": err or "token"}))
        STORE.append({"id": len(STORE) + 1, "body": "[user1] " + wc.build_body(c)})
        self.send(200, '{"ok":true}')


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Stub)
threading.Thread(target=srv.serve_forever, daemon=True).start()
URL = "http://127.0.0.1:%d/wiki/plan.html" % srv.server_address[1]
SEL = ("var p=document.querySelectorAll('main p')[1];var t=p.firstChild;var r=document.createRange();"
       "r.setStart(t,0);r.setEnd(t,%d);var s=getSelection();s.removeAllRanges();s.addRange(r);")
with sync_playwright() as pw:
    b = pw.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL") else pw.chromium.launch()
    ctx = b.new_context(viewport={"width": 375, "height": 667}, is_mobile=True, has_touch=True)
    pg = ctx.new_page()
    errs = []
    pg.on("pageerror", lambda e: errs.append(str(e)))
    pg.goto(URL); pg.wait_for_timeout(300)
    check("no Comment button before a selection", pg.locator("#cbtn").is_hidden())
    pg.evaluate(SEL % 14)
    pg.wait_for_timeout(200)
    check("selecting text shows the Comment button", pg.locator("#cbtn").is_visible())
    pg.screenshot(path=os.path.join(OUT, "wiki-1-select.png"))
    pg.locator("#cbtn").tap()
    check("tapping Comment opens the box with the quote", pg.locator("#cbox textarea").is_visible()
          and "Second para" in pg.locator("#cbox blockquote").inner_text())
    pg.locator("#cbox textarea").fill("Please say more here")
    pg.screenshot(path=os.path.join(OUT, "wiki-2-box.png"))
    pg.locator("#cbox button", has_text="Send").tap()
    pg.wait_for_selector("mark.cm", timeout=5000)
    check("sent: the quote is highlighted", pg.locator("mark.cm").count() >= 1 and not errs)
    check("the stored comment has quote, anchor and marker",
          len(STORE) == 1 and "> Second para" in STORE[0]["body"] and "<!-- wiki-quote:" in STORE[0]["body"]
          and "Link: wiki/plan.html#" in STORE[0]["body"])
    pg.reload(); pg.wait_for_selector("mark.cm", timeout=5000)
    pg.locator("mark.cm").first.tap()
    check("after reload, tapping the highlight shows the comment", "Please say more here" in pg.locator("#cbox").inner_text())
    pg.screenshot(path=os.path.join(OUT, "wiki-3-highlight.png"))
    pg.locator("#cbox button", has_text="Close").tap()
    pg.route("**/wiki/plan.html", lambda r: r.fulfill(
        status=200, content_type="text/html",
        body=open(os.path.join(SITE, "plan.html")).read().replace("Second para", "Edited line")))
    pg.reload(); pg.wait_for_timeout(500)
    check("changed text: no highlight, listed under the changed-text note",
          pg.locator("mark.cm").count() == 0 and "Comments on changed text" in pg.locator("#cold").inner_text())
    pg.screenshot(path=os.path.join(OUT, "wiki-4-changed.png"))
    pg.unroute("**/wiki/plan.html")
    pg.goto(URL); pg.wait_for_timeout(300)
    pg.evaluate("getSelection().removeAllRanges()"); pg.wait_for_timeout(200)
    bx = pg.locator("main p").nth(2).bounding_box()
    x, y = bx["x"] + 20, bx["y"] + 8
    pg.touchscreen.tap(x, y); pg.touchscreen.tap(x, y); pg.wait_for_timeout(300)
    check("double tap selects the block and shows Comment",
          pg.evaluate("getSelection().toString().length") > 10 and pg.locator("#cbtn").is_visible())
    b.close()
print("failed %d" % fails)
sys.exit(1 if fails else 0)
