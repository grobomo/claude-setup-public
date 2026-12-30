#!/usr/bin/env python3
"""test_header_buttons_tap44.py (#4274, #4285, part of #1728): the header icon
buttons #new #refresh #gear #chattab keep a 44x44 px tap target."""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, "lib"))
from tap44 import small_buttons  # noqa: E402
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
m = re.search(r"#new,#refresh,#gear,#chattab\{([^}]*)\}", src)
rule = m.group(1) if m else ""
ok = [("rule found", bool(m)),
      ("min 44x44", "min-width:44px;min-height:44px" in rule),
      ("glyph size kept", "font-size:var(--fs-2xl)" in rule),
      ("chattab width auto", "#chattab{width:auto;" in src),
      # #4285: the measured-box rule take-screenshots.py applies
      ("44x44 passes", small_buttons({"#new": {"width": 44, "height": 44}}) == []),
      ("hidden skipped", small_buttons({"#gear": None}) == []),
      ("43 wide fails", small_buttons({"#new": {"width": 43, "height": 50}}) == ["#new 43.0x50.0"]),
      ("43.9 high fails", len(small_buttons({"#chattab": {"width": 80, "height": 43.9}})) == 1)]
bad = 0
for n, v in ok:
    print(("PASS  " if v else "FAIL  ") + n)
    bad += not v
print("failed %d" % bad)
sys.exit(1 if bad else 0)
