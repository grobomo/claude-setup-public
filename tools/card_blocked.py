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


def assigned_to(card):
    """Worker name assigned to CARD (STATE_DIR/ASSIGN/WORKER, written by
    tools/assign-worker), or "". The user assigned it on purpose, so the
    blocked label must not hold that worker's PRs. A missing dir, an
    unreadable file or one that is not a card number counts as no
    assignment (the card stays held)."""
    d = os.path.join(os.environ.get("STATE_DIR") or os.path.join(
        os.environ.get("XDG_STATE_HOME")
        or os.path.expanduser("~/.local/state"), "claude-setup"), "ASSIGN")
    # #3950: the retired dir PIN counts too until tools/migrate-assign-names ran
    for dd in (d, os.path.join(os.path.dirname(d), "PIN")):  # retired-ok
        try:
            names = sorted(os.listdir(dd))
        except OSError:
            continue
        for w in names:
            try:
                with open(os.path.join(dd, w)) as f:
                    if f.read().strip().lstrip("#") == str(card):
                        return w
            except (OSError, ValueError):
                pass
    return ""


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
    if LABEL in names and not assigned_to(card):
        return f"card #{card} is blocked, not merged"
    return ""


def blocked_cards(gh="gh", assigned=None):
    """Set of card numbers (str) labelled blocked, one gh call; None
    when it cannot be read (the sweep then skips nothing: the merge
    tools still refuse on their own). A blocked card a worker is
    assigned to is left out; if ASSIGNED is a dict it gets {card: worker}
    for those, so the caller can log them."""
    repo = board_repo.board_repo()
    if not repo:
        return None
    rc, out = _gh(gh, "api",
                  f"repos/{repo}/issues?labels={LABEL}&state=open&per_page=100")
    try:
        if rc:
            raise ValueError(rc)
        cards = {str(c["number"]) for c in json.loads(out)}
    except (ValueError, TypeError, KeyError):
        return None
    for c in sorted(cards):
        w = assigned_to(c)
        if w:
            cards.discard(c)
            if assigned is not None:
                assigned[c] = w
    return cards
