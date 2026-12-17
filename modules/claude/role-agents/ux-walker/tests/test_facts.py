#!/usr/bin/env python3
"""Tests for ux-walker/facts.py (#1044). Run: python3 -I THIS_FILE.

Plain-Python parts run anywhere. The browser part loads a static
HTML fixture (a 30 px and a 48 px button, a too-wide box, grey text,
a console error) and needs Playwright and a browser; without them it
prints "skip". CI runs it from take-screenshots.sh (Chrome); here
  tools/check-comms-app-browser --run \\
    modules/claude/role-agents/ux-walker/tests/test_facts.py DIR
runs it in the offline browser container (extra args are ignored).
"""
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location(
    "facts", os.path.join(HERE, "..", "facts.py"))
facts = importlib.util.module_from_spec(spec)
spec.loader.exec_module(facts)

fails = []


def check(name, ok):
    print(("ok   " if ok else "FAIL ") + name, flush=True)
    if not ok:
        fails.append(name)


FIXTURE = """<!doctype html><html><head><meta name=viewport
content="width=device-width"><style>
body { margin: 0; font: 16px sans-serif; background: #fff; color: #111 }
button { border: 0; padding: 0; display: block; margin: 8px }
#small { width: 30px; height: 30px }
#big { width: 48px; height: 48px }
#wide { width: 500px; height: 10px }
#scroller { overflow-x: auto; width: 100px }
#inside { width: 400px; height: 10px }
#grey { color: #aaa }
</style></head><body>
<button id=small>s</button><button id=big>b</button>
<div id=wide></div><div id=scroller><div id=inside></div></div>
<p id=grey>grey text</p><p id=dark>dark text</p>
<script>console.error('fixture error')</script>
</body></html>"""

# 1. plain Python
f = {"boxes": [{"sel": "#a", "w": 30, "h": 48}, {"sel": "#b", "w": 48, "h": 48},
               {"sel": "#c", "w": 44, "h": 43}, {"sel": "#d", "w": 44, "h": 44}]}
check("1 small_targets: 30 wide and 43 high flagged, 44 and 48 not",
      [b["sel"] for b in facts.small_targets(f)] == ["#a", "#c"])
check("1b page_name", [facts.page_name(p) for p in ("/", "/chat", "/a/b")]
      == ["list", "chat", "a-b"])
check("1c no args -> usage, exit 2", facts.main(["facts.py"]) == 2)

# 2. browser
try:
    from playwright.sync_api import sync_playwright
except ImportError:
    sync_playwright = None
    print("skip 2 browser part: no playwright here")
if sync_playwright:
    with sync_playwright() as p:
        cdp = os.environ.get("PW_CDP_URL")
        b = (p.chromium.connect_over_cdp(cdp) if cdp
             else p.chromium.launch(channel="chrome"))
        ctx = b.new_context(viewport=facts.VIEW)
        page = ctx.new_page()
        msgs = facts.watch_console(page)
        page.set_content(FIXTURE)
        r = facts.collect(page, msgs)
        ctx.close()
        b.close()
    by = {x["sel"]: x for x in r["boxes"]}
    check("2 both buttons measured", "#small" in by and "#big" in by)
    check("2b 30 px button: 30x30", (by.get("#small") or {}).get("w") == 30
          and by["#small"]["h"] == 30)
    small = [x["sel"] for x in facts.small_targets(r)]
    check("2c 30 px button flagged", "#small" in small)
    check("2d 48 px button not flagged", "#big" not in small)
    check("2e viewport 390", r["view_w"] == 390)
    ov = [x["sel"] for x in r["overflow"]]
    check("2f 500 px box overflows, doc wider than view",
          "#wide" in ov and r["doc_w"] > 390)
    check("2g box inside a scroll box is not overflow", "#inside" not in ov)
    cr = {x["sel"]: x["ratio"] for x in r["contrast"]}
    check("2h grey #aaa on white: ratio 2.32", cr.get("#grey") == 2.32)
    check("2i #111 on white: ratio above 4.5", cr.get("#dark", 0) > 4.5)
    check("2j console error caught",
          any("fixture error" in m for m in r["console"]))

print("%d failed check(s)" % len(fails))
sys.exit(1 if fails else 0)
