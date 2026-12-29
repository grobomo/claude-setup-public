#!/usr/bin/env python3
"""#3355: planner-playbook.md exists, has its 5 headings, and
tools/scan-for-private-data.py finds nothing in it."""
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.environ.get("ROOT") or os.path.abspath(
    os.path.join(os.path.dirname(__file__), "..", ".."))
PB = os.path.join(ROOT, "modules/runner/planner-playbook.md")
HEADS = ["## Steps", "## Gaps", "## Choosing work",
         "## Card format", "## Checks before posting"]
fails = []
if not os.path.isfile(PB):
    print("FAIL: missing " + PB)
    sys.exit(1)
lines = open(PB, encoding="ascii").read().splitlines()
for h in HEADS:
    if h not in lines:
        fails.append("no heading " + h)
if "#1728" not in lines[0] or "NP" not in lines[0]:
    fails.append("first line must name card NP and #1728")
# #3366, #3828: Steps keep the manager's order: goal, cause, options, smallest step.
# Each entry: (words the step must hold, feed rows and files it keeps).
ORDER = [
    ("goal", ["newest user words", "delegate"]),
    ("cause", ["pain-NAME", "case-NAME", "unit-U", "ci-WORKFLOW",
               "card history", "lessons", "decisions", "path:line"]),
    ("options", ["plan-N", "rebuild-master-plan.md",
                 "rebuild-phase-*.md", "MEMORY.md", "CLAUDE.md",
                 "wiki/worker-notes.md", "Grep and Glob"]),
    ("smallest step", ["mutation", "unknowns"]),
    ("open work", ["card-N", "cards on the same files",
                   "Choosing work", "Card format"]),
    ("checks before posting", []),
]
i = lines.index("## Steps")
j = lines.index("## Gaps")
steps = [x for x in lines[i + 1:j] if x.strip()]
if len(steps) != len(ORDER):
    fails.append("Steps: want %d, got %d" % (len(ORDER), len(steps)))
else:
    for n, (st, (key, keep)) in enumerate(zip(steps, ORDER), 1):
        if not st.startswith("%d. " % n) or key.lower() not in st.lower():
            fails.append("step %d must be about: %s" % (n, key))
        for k in keep:
            if k.lower() not in st.lower():
                fails.append("step %d lost: %s" % (n, k))
d = tempfile.mkdtemp()
try:
    shutil.copy(PB, d)
    r = subprocess.run([sys.executable, "-I",
                        os.path.join(ROOT, "tools/scan-for-private-data.py"),
                        d], capture_output=True, text=True)
    if r.returncode != 0:
        fails.append("scan finding: " + (r.stdout + r.stderr).strip())
finally:
    shutil.rmtree(d)
for f in fails:
    print("FAIL: " + f)
print("ok" if not fails else "%d failed" % len(fails))
sys.exit(1 if fails else 0)
