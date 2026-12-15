#!/usr/bin/env python3
"""test_drag_hint.py: drag hint clears; drag only from the handle (#615).

No node here, so the page JS is checked as text.
Run: python3 -I test_drag_hint.py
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


i = src.index("function dragb(")
blk = src[i:src.index("function row(", i)]
check("dnote clears #cstat after 4000 ms",
      re.search(r'function dnote\(m\)\{[^}]*setTimeout\(.*,4000\)\}', src) is not None)
check("clear only if text unchanged", "if(S.textContent==m)S.textContent=\"\"" in src)
check("hint goes through dnote", 'dnote("Different priority: drop inside P"' in blk)
check("no raw #cstat write left in drag code", '$("cstat").textContent' not in blk)
check("drag starts on the handle only", blk.count("onpointerdown") == 1
      and "b.onpointerdown" in blk)
check("row has no pointerdown/touchstart drag",
      "li.onpointerdown" not in src and "li.ontouchstart" not in src)
check("handle blocks scroll (touch-action:none)",
      re.search(r'\.drg\{[^}]*touch-action:none', src) is not None)
print("failed", fails)
sys.exit(1 if fails else 0)
