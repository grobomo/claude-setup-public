#!/usr/bin/env python3
"""test_help_hidden_in_dialog.py: "?" hides under form dialogs (#972).

No browser here, so the page CSS is checked as text; the real boxes
are measured in take-screenshots.py (no_help_over).
Run: python3 -I test_help_hidden_in_dialog.py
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


for d in ("newmodal", "setmodal"):
    m = re.search(r'body:has\(#' + d + r':not\(\[hidden\]\)\) #help'
                  r'[^{]*\{([^}]*)\}', src)
    check(f"? is hidden while #{d} is open",
          bool(m) and "display:none" in m.group(1))
check("the ? button itself is still shown by default",
      re.search(r'#help\{position:fixed[^}]*z-index:9000', src) is not None)
print(f"failed {fails}")
sys.exit(1 if fails else 0)
