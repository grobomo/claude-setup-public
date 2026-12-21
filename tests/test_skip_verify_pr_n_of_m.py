"""#1756: "(PR n of m)" with n < m keeps card N open at merge.

Unit test of skip_verify in tools/route-merge-green-prs.
"""
import importlib.machinery
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "tools", "route-merge-green-prs")
loader = importlib.machinery.SourceFileLoader("rmg", SRC)
spec = importlib.util.spec_from_loader("rmg", loader)
rmg = importlib.util.module_from_spec(spec)
loader.exec_module(rmg)

CASES = [
    # (title, partial?)
    ("#1754 Hub API contract (PR 1 of 2)", True),
    ("#1754 Hub stub (PR 2 of 2)", False),
    ("#1754 Hub stub (pr 2 of 3)", True),
    ("#1754 Hub stub", False),
    ("#1755 Harness (part of #1728)", False),
    ("#1751 Deny hook (part of #1751)", True),
    ("Docs fix (PR 1 of 2)", True),
]

fails = 0
for title, want in CASES:
    got = rmg.skip_verify(title) is not None
    ok = got == want
    fails += not ok
    print(("PASS" if ok else "FAIL"), repr(title), "partial" if got else "full")
note = rmg.skip_verify("#1754 X (PR 1 of 2)") or ""
if "#1754 stays open" not in note:
    fails += 1
    print("FAIL note text:", note)
print(f"{len(CASES) + 1 - fails} passed, {fails} failed")
sys.exit(1 if fails else 0)
