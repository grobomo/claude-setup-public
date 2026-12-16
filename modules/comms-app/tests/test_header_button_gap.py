#!/usr/bin/env python3
"""test_header_button_gap.py: Back (x) and priority apart (#724).

No browser here, so the page CSS is checked as text; the real
boxes are measured in take-screenshots.py (checks 4h, #724).
Run: python3 -I test_header_button_gap.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


def rule(sel):
    """Body of the CSS rule that starts with this selector."""
    m = re.search(r'(?:^|\})' + re.escape(sel) + r'\{([^}]*)\}', src, re.M)
    return m.group(1) if m else ""


mp, pin = rule("#mp"), rule("#mpin .pin")
mrow, close = rule("#mrow"), rule("body.conv #close")
check("priority select has no negative margin (no overlap upward)",
      "margin:8px 0" in mp and "-11px" not in mp)
check("pin button has no negative margin", "margin:0;" in pin)
check("priority select keeps a 44 px tap target", "min-height:44px" in mp)
check("meta row clears the floated Back (x), never beside it",
      "clear:both" in mrow)
check("meta row starts 8 px below Back (x)", "margin:8px 0" in mrow)
check("Back (x) is a 44 x 44 px tap target",
      "min-width:44px" in close and "min-height:44px" in close)
# Every declaration must be "prop:value": a missing ";" glues two
# together and the browser drops both (the bug in the first draft).
decls = [d for d in close.split(";") if d.strip()]
check("Back (x) rule: each declaration is one prop:value",
      all(re.fullmatch(r"\s*[a-z-]+:[^:]*", d) for d in decls))
check("Back (x) rule: color ends with ; before min-width",
      "var(--bubble);min-width:44px" in close)
print("failed %d" % fails)
sys.exit(1 if fails else 0)
