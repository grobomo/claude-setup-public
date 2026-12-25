"""Review shadow (rebuild Phase 5-10, #1807, part of #1728).

Compares, per (PR, head sha), the reviewer's hub verdict with the manager's
real review. Pure functions: the caller reads the hub and GitHub; nothing
here writes to GitHub (there is no gh call and no network in this file).

Inputs (lists of dicts):
  prs      {"pr": 7, "sha": "abc", "tier": "S", "ci_green_at": epoch}
  verdicts {"pr": 7, "sha": "abc", "verdict": "ok"|"changes", "at": epoch}
  reviews  {"pr": 7, "sha": "abc", "verdict": "ok"|"changes", "at": epoch}
           the manager's answer with the commit it was made on: a PR review,
           an approve-pr .ok file, or an owner send-back comment (#3074;
           modules/phase5/review_tick.py reads them).
Classes (rebuild-phase-5.md, "Shadow compares"):
  unsafe   new ok, manager changes
  differs  new changes, manager ok (over-strict; allowed within the bar)
  missing  no verdict MISSING_AFTER seconds after CI went green
  match    same answer
Matching is by (pr, sha) only: a new head sha is a new item and the old
verdict is not reused for it. Only tier S PRs are compared (a manager review
exists only for them). An item with no manager answer yet, or still inside
the 60 minutes with no verdict, gives no row (pending). Rows are ledger rows
(pair "review"); the ledger counts each item once, in its worst class.
"""
import importlib.util
import os

_HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("ledger", os.path.join(_HERE, "ledger.py"))
ledger = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(ledger)

PAIR = "review"
MISSING_AFTER = 3600
DAY = 24 * 3600
ANSWERS = ("ok", "changes")


def key(pr, sha):
    return "%s@%s" % (pr, sha)


def _latest(items):
    """(pr, sha) -> newest valid answer. Anything else is ignored."""
    out = {}
    for it in items:
        if it.get("verdict") not in ANSWERS or not it.get("sha"):
            continue
        k = (it["pr"], it["sha"])
        if k not in out or it.get("at", 0) >= out[k].get("at", 0):
            out[k] = it
    return out


def classify(new, old):
    """Class from the new and the manager's answer (each 'ok'/'changes')."""
    if new == old:
        return "match"
    return "unsafe" if new == "ok" else "differs"


def compare(prs, verdicts, reviews, now, tiers=("S",)):
    """Ledger rows for every item that can be judged now."""
    vs, rs = _latest(verdicts), _latest(reviews)
    rows = []
    for p in prs:
        if p.get("tier") not in tiers:
            continue
        k = (p["pr"], p["sha"])
        v, r = vs.get(k), rs.get(k)
        if r is None:
            continue  # the manager has not answered this head yet: nothing to compare
        old = {"kind": r["verdict"]}
        if v is None:
            green = p.get("ci_green_at")
            if green is None or now - green < MISSING_AFTER:
                continue  # still inside the 60 minutes
            rows.append(ledger.row(PAIR, key(*k), old, None, now, cls="missing"))
            continue
        new = {"kind": v["verdict"]}
        rows.append(ledger.row(PAIR, key(*k), old, new, now,
                               cls=classify(v["verdict"], r["verdict"])))
    return rows


def runs_left(run_times, now, cap=10):
    """Reviewer runs still allowed in the last 24 h (the limiter row)."""
    return max(0, cap - sum(1 for t in run_times if t > now - DAY))


def may_start(run_times, now, cap=10):
    return runs_left(run_times, now, cap) > 0


def to_start(prs, verdicts, run_times, now, cap=10, tiers=("S",)):
    """Heads that need a reviewer run, oldest CI-green first, cut to the cap.
    A head with a verdict for ITS sha is done; a verdict for another sha is not."""
    have = _latest(verdicts)
    todo = [p for p in prs if p.get("tier") in tiers and (p["pr"], p["sha"]) not in have]
    todo.sort(key=lambda p: p.get("ci_green_at") or 0)
    return todo[:runs_left(run_times, now, cap)]


def role_cap(path):
    """daily_runs from the role file; a broken file fails closed to 0."""
    import json
    try:
        with open(path) as f:
            n = int(json.load(f)["daily_runs"])
        return n if n >= 0 else 0
    except (OSError, ValueError, KeyError, TypeError):
        return 0
