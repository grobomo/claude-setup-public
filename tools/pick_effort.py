#!/usr/bin/env python3
"""Pick a worker's --effort level per task (#4012, decision 0279).

pick(labels, size, plan_text, fix_runs) -> (level, reason)
Pure function: no I/O except reading EFFORTS from tools/route-start
(one list, no copy). Not wired in yet; see wiki/plans/effort-per-task.md.
Rules, first match wins:
  1 label "effort:LEVEL" (LEVEL valid)  -> LEVEL
  2 fix_runs >= 2                       -> high
  3 plan_text names a risky area        -> high
  4 fix_runs == 1                       -> medium
  5 size (changed lines) >= 300         -> medium
  6 otherwise                           -> low (decision 0101)
"""
import ast
import os
import re

ROUTE_START = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                           "route-start")
RISKY = re.compile(r"\b(sudo|secret|token|migration|security|"
                   r"concurrency|race condition)\b", re.I)
BIG_LINES = 300


def efforts():
    """EFFORTS tuple read from tools/route-start (parsed, not run)."""
    with open(ROUTE_START, encoding="utf-8") as f:
        tree = ast.parse(f.read())
    for node in tree.body:
        if (isinstance(node, ast.Assign) and any(
                isinstance(t, ast.Name) and t.id == "EFFORTS"
                for t in node.targets)):
            return tuple(ast.literal_eval(node.value))
    raise RuntimeError("EFFORTS not found in route-start")


def pick(labels, size, plan_text, fix_runs):
    levels = efforts()
    for lab in labels or ():
        if lab.startswith("effort:") and lab[7:] in levels:
            return lab[7:], "label " + lab
    if fix_runs >= 2:
        return "high", "fix_runs>=2: two reviews did not settle it"
    m = RISKY.search(plan_text or "")
    if m:
        return "high", "plan names risky area: " + m.group(1).lower()
    if fix_runs == 1:
        return "medium", "fix_runs=1: one review sent it back"
    if size is not None and size >= BIG_LINES:
        return "medium", "size>=%d lines" % BIG_LINES
    return "low", "default (decision 0101)"


if __name__ == "__main__":
    import sys
    a = sys.argv[1:]
    lv, why = pick(a[0].split(",") if a and a[0] else [],
                   int(a[1]) if len(a) > 1 and a[1] else None,
                   a[2] if len(a) > 2 else "",
                   int(a[3]) if len(a) > 3 else 0)
    print(lv, "-", why)
