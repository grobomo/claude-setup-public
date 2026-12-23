"""card_blocked: is the card of a PR labelled blocked? (#2541)

Every merge path checks it, not only the sweep (part of #1728):
self-merge-pr and hand-merge-pr call refusal() just before the
merge call; route-merge-green-prs skips the PRs of blocked_cards().
The card is found as is_p0_pr does: a leading #N, else
"(part of #N)". Labels are read on the board repo
(board_repo.board_repo()), one gh REST call.
"""
import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
import board_repo  # noqa: E402

LABEL = "blocked"


def card_of(title):
    """The card number (str) of a PR title, or ""."""
    t = title or ""
    m = re.match(r"\s*#([0-9]+)\b", t) or re.search(
        r"\(part of #([0-9]+)\)", t)
    return m.group(1) if m else ""


def _gh(gh, *a):
    try:
        r = subprocess.run([gh, *a], capture_output=True, text=True,
                           timeout=60)
    except (OSError, subprocess.TimeoutExpired):
        return 1, ""
    return r.returncode, r.stdout


def refusal(title, gh="gh"):
    """"" = merge may go on; else the 'not merged' reason. Fails
    closed: no card, no board repo or an unreadable label list all
    refuse."""
    card = card_of(title)
    if not card:
        return "no card number in the PR title; cannot check blocked"
    repo = board_repo.board_repo()
    if not repo:
        return f"card #{card}: no board repo; cannot check blocked"
    # REST, not `gh issue view` (GraphQL): the GraphQL budget ran out
    # hourly with one view per PR per sweep (#1374).
    rc, out = _gh(gh, "api", f"repos/{repo}/issues/{card}/labels?per_page=100")
    try:
        if rc:
            raise ValueError(rc)
        names = {str(x["name"]) for x in json.loads(out)}
    except (ValueError, TypeError, KeyError):
        return f"card #{card}: cannot read its labels (fail closed)"
    if LABEL in names:
        return f"card #{card} is blocked, not merged"
    return ""


def blocked_cards(gh="gh"):
    """Set of card numbers (str) labelled blocked, one gh call; None
    when it cannot be read (the sweep then skips nothing: the merge
    tools still refuse on their own)."""
    repo = board_repo.board_repo()
    if not repo:
        return None
    rc, out = _gh(gh, "api",
                  f"repos/{repo}/issues?labels={LABEL}&state=open&per_page=100")
    try:
        if rc:
            raise ValueError(rc)
        return {str(c["number"]) for c in json.loads(out)}
    except (ValueError, TypeError, KeyError):
        return None
