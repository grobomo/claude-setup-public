"""Planner shadow (rebuild Phase 5-14, #1808, part of #1728).

Cards the new planner WOULD file against the cards the old planner filed,
matched by title (case, spacing and a leading "#N" or "[tag]" ignored).
  both            -> match
  filed only      -> missing  (the new planner would have skipped it)
  would-file only -> extra
Pure: nothing is filed; drafts may go to ledger.ShadowOutbox.
"""
import importlib.util
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
PAIR = "builds"

_spec = importlib.util.spec_from_file_location("ledger", os.path.join(HERE, "ledger.py"))
ledger = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(ledger)


def norm_title(t):
    t = re.sub(r"^\s*(?:#\d+|\[[^\]]*\])\s*", "", t or "")
    return " ".join(t.lower().split())


def compare_plan(would_file, filed, at):
    """Rows for two lists of titles."""
    old = {norm_title(t): t for t in filed}
    new = {norm_title(t): t for t in would_file}
    rows = []
    for key in sorted(set(old) | set(new)):
        o = {"kind": "file", "title": old[key]} if key in old else None
        n = {"kind": "file", "title": new[key]} if key in new else None
        rows.append(ledger.row(PAIR, "plan:" + key, o, n, at))
    return rows
