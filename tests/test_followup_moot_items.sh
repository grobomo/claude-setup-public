#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4674: a review naming only CI red at an earlier commit, or a PR
# description edit, files no follow-up card; a real code item stays.
cd "$(dirname "$0")/.." || exit 1
exec python3 -I - <<'PY'
import atexit, importlib.machinery, importlib.util, os, shutil, sys, tempfile
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
os.environ.update(XDG_STATE_HOME=T + "/x", STATE_DIR=T + "/st")
sys.path.insert(0, "tools")
ld = importlib.machinery.SourceFileLoader("sweepmod", "tools/route-merge-green-prs")
mod = importlib.util.module_from_spec(importlib.util.spec_from_loader("sweepmod", ld))
ld.exec_module(mod)
fails = 0
def check(name, ok):
    global fails
    print(("ok   " if ok else "FAIL ") + name)
    fails += not ok
def rv(*items):
    return "[auto-review] changes\n\nFixes:\n" + "".join(
        f"{i}. {x}\n" for i, x in enumerate(items, 1)) + "\nMore text\n"
H1 = "fe5f08f" + "0" * 33   # PR 4074 merged head
H2 = "3112c3a" + "0" * 33   # PR 4078 merged head
a = rv("CI is red at f558aad: the test job fails. Rebase and rerun.")
check("4593: CI red at earlier commit -> none", mod.code_fixes(a, H1) == [])
b = rv("Fix CI, which failed at 85d4068 on the shell check.",
       "Update the PR description with the real diff stat.")
check("4590: earlier CI + body edit -> none", mod.code_fixes(b, H2) == [])
c = rv("CI is red at f558aad: rerun.",
       "tools/route-x.py: handle the empty list. It crashes.",
       "No RCA page: add wiki/rca/NNNN-x.md.")
r = mod.code_fixes(c, H1)
check("4594: real items kept, CI item dropped", len(r) == 2 and r[0].startswith("tools/route-x.py"))
d = rv("CI is red at fe5f08f: the test job fails.")
check("CI red at the merged head stays", len(mod.code_fixes(d, H1)) == 1)
check("CI red with no sha stays", len(mod.code_fixes(rv("CI is red: fix it."), H1)) == 1)
check("no head given: old behaviour", len(mod.code_fixes(a)) == 1)
check("description edit of a file stays",
      len(mod.code_fixes(rv("PR description and README.md must agree."), H1)) == 1)
sys.exit(1 if fails else 0)
PY
