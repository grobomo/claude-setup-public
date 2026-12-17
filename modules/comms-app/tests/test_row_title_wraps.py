#!/usr/bin/env python3
"""test_row_title_wraps.py: a long title never pushes the pin off screen (#963).

No browser here, so the page CSS is checked as text; the real box
check is fits-390 in tools/snap-live-app.
Run: python3 -I test_row_title_wraps.py
"""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


for box in ("#nowl", "#pins", "#list"):
    sel = box + " li>span:not([class])"
    m = re.search(re.escape(sel) + r"[^{]*\{([^}]*)\}", src)
    body = m.group(1) if m else ""
    check(box + " title span can shrink (min-width:0)", "min-width:0" in body)
    check(box + " title span wraps long words", "overflow-wrap:anywhere" in body)
print("failed %d" % fails)
sys.exit(1 if fails else 0)
