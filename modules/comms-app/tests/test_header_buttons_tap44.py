#!/usr/bin/env python3
"""test_header_buttons_tap44.py (#4274, part of #1728): the header icon
buttons #new #refresh #gear #chattab keep a 44x44 px tap target."""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
m = re.search(r"#new,#refresh,#gear,#chattab\{([^}]*)\}", src)
rule = m.group(1) if m else ""
ok = [("rule found", bool(m)),
      ("min 44x44", "min-width:44px;min-height:44px" in rule),
      ("glyph size kept", "font-size:var(--fs-2xl)" in rule),
      ("chattab width auto", "#chattab{width:auto;" in src)]
bad = 0
for n, v in ok:
    print(("PASS  " if v else "FAIL  ") + n)
    bad += not v
print("failed %d" % bad)
sys.exit(1 if bad else 0)
