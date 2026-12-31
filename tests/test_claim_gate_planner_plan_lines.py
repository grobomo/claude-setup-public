"""#4356: planner plan lines (title, Approach:, Unknowns:, Files:,
Acceptance:) reach no extractor call; Problem:/Found: lines do; a result
word in an Approach: line is still checked. Hermetic: the extractor hook
is a stub that saves the text it is given; evidence is a repo path:line.
"""
import atexit, os, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "tools"))
import claim_gate  # noqa: E402

PLANNER = "secretary say --as L4 planner"
# Lines copied from refused planner draft dl-598b9af0 (card #4356).
DRAFT = """[L4 planner] Plan:

1. dl-598b9af0: Claim gate skips a planner item's plan lines (part of #1728)
Problem: every item line goes to the extractor because the Plan block ends at the blank line.
Found: tools/claim_gate.py:1 says: "x" (evidence 1)
Approach: for a planner item, drop the numbered title line and the Approach:, Unknowns:, Files:, Acceptance: lines before the extractor{EXTRA}
Unknowns: whether 2 files need the drop too
Files: tools/claim_gate.py, tests/test_claim_gate_planner_plan_lines.py (new)
Acceptance: run-local-tests passes; the test shows plan lines reach no extractor call

Evidence: tools/claim_gate.py:1
"""


def run(text, poster):
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    out = os.path.join(d, "seen")
    hook = os.path.join(d, "hook")
    with open(hook, "w") as f:
        f.write("#!/bin/sh\ncat \"$1\" > %s\n" % out)
    os.chmod(hook, 0o755)
    os.environ.update(CLAIM_GATE_HOOK=hook, STATE_DIR=d,
                      BREAK_GLASS_FILE=os.path.join(d, "none"))
    probs = claim_gate.check(text, poster)
    seen = open(out).read() if os.path.exists(out) else ""
    return probs, seen


fails = 0


def ok(cond, what):
    global fails
    print(("ok   " if cond else "FAIL ") + what)
    fails += not cond


probs, seen = run(DRAFT.format(EXTRA=""), PLANNER)
ok(probs == [], "planner draft allowed: %r" % probs)
for label in ("1. dl-598b9af0", "Approach:", "Unknowns:", "Files:",
              "Acceptance:"):
    ok(label not in seen, "extractor never sees %r" % label)
ok("Found: tools/claim_gate.py:1" in seen, "Found: line reaches the extractor")
ok("Problem: every item" in seen, "Problem: line reaches the extractor")
ok("Evidence: tools/claim_gate.py:1" in seen, "Evidence line kept")

probs, seen = run(DRAFT.format(EXTRA=". The bug is fixed."), PLANNER)
ok("The bug is fixed." in seen, "result word in Approach: still checked")

# Other posters keep the old behaviour: the lines go to the extractor.
probs, seen = run(DRAFT.format(EXTRA=""), "secretary say")
ok("Approach:" in seen, "non-planner poster unchanged")

# #4435: a numbered Evidence list (shape of refused planner draft 3,
# card #4435) keeps its entries; a trigger word is in the Problem line.
LISTED = """[L4 planner] Plan:

1. dl-516bf184: Claim gate cuts plan lines above Evidence only
Problem: the planner tick failed because each entry was cut.
Found: tools/claim_gate.py:1 says: "x" (evidence 1)
Approach: cut plan lines only above the header

Evidence:
1. tools/claim_gate.py:1
2. tests/test_claim_gate_planner_plan_lines.py:1
"""
probs, seen = run(LISTED, PLANNER)
ok(not any("is empty" in p for p in probs),
   "numbered Evidence list not empty: %r" % probs)
ok(probs == [], "numbered Evidence draft allowed: %r" % probs)
for e in ("1. tools/claim_gate.py:1",
          "2. tests/test_claim_gate_planner_plan_lines.py:1"):
    ok(e in seen, "hook sees entry %r" % e)
ok("1. dl-516bf184" not in seen, "title above header still cut")

print("FAILS:", fails)
sys.exit(1 if fails else 0)
