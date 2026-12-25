"""#1952: a review follow-up keeps the parent card's p0-of-N label.
Run: python3 -I tests/test_merge_sweep_followup_label.py"""
import atexit, importlib.machinery, importlib.util, os, shutil
import stat, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
os.environ.update(XDG_STATE_HOME=T + "/x", STATE_DIR=T + "/st",
                  REVIEW_DIR=T + "/rv", PR_REPO="o/p", REPO="o/board")
sys.path.insert(0, os.path.join(HERE, "..", "tools"))
path = os.path.join(HERE, "..", "tools", "route-merge-green-prs")
ld = importlib.machinery.SourceFileLoader("sweepmod", path)
mod = importlib.util.module_from_spec(importlib.util.spec_from_loader("sweepmod", ld))
ld.exec_module(mod)


def stub(name, body):
    p = f"{T}/{name}"
    open(p, "w").write("#!/bin/sh\n" + body)
    os.chmod(p, 0o755)
    return p


log = T + "/calls.log"
board = stub("board", f'echo "board $*" >>{log}\nexit 0\n')
sec = stub("sec", "exit 0\n")
gh = stub("gh", 'case "$3" in\n'
          '10) echo \'{"labels":[{"name":"p0-of-1728"},{"name":"x"}]}\';;\n'
          '11) echo \'{"labels":[{"name":"worker-ok"}]}\';;\n'
          '*) exit 1;;\nesac\n')
os.environ.update(BOARD=board, SECRETARY=sec, GH=gh)
sw = mod.Sweep("o/p", False)
REVIEW = "[auto-review] changes\n\nFixes:\n1. tools/x.py: handle the empty case\n"
fails = 0


def last_add(card):
    open(log, "w").close()
    sw.followup_card("PR", "7", card, "d" * 40, REVIEW)
    return [l for l in open(log) if l.startswith("board add")][-1]


def check(name, ok):
    global fails
    print(("ok   " if ok else "FAIL ") + name)
    fails += not ok


check("p0 parent: label passed", last_add("10").strip().endswith("--label p0-of-1728"))
check("other labels not copied", "worker-ok" not in last_add("10"))
check("plain parent: no label", "--label" not in last_add("11"))
check("lookup fails: no label, card still made", "--label" not in last_add("12"))

# #3050: code_fixes keeps a PR-body fix that also names a repo file.
def fixes(*items):
    txt = "Fixes:\n" + "".join(f"{i}. {x}\n" for i, x in enumerate(items, 1))
    return mod.code_fixes(txt)


FIX2 = ("Add the missing decision record and fix the PR body: it names"
        " wiki/decisions/0001-x.md as accepted. Then re-run the tests.")
check("PR body + repo path: kept", fixes(FIX2) == [FIX2])
check("PR body + lesson word only: dropped (#949)", len(fixes("Fix the PR body and the lesson line.")) == 0)
check("PR body only: dropped",
      fixes("Fix the PR body: it says the job timeout is 1500 s.") == [])
check("no PR body: kept", len(fixes("Handle the empty case.")) == 1)
sys.exit(1 if fails else 0)
