"""filer_route_label: the route label a filer gives a new card (#4892).

One rule for every filer (tools/file-delegate-cards, modules/runner/
p0_step.py): while the router's P0 file (STATE_DIR/P0) names card N,
a card that is "(part of #N)" or "(part of #M)" where card M already
carries p0-of-N gets p0-of-N, else the router default (None here: the
caller adds no label, or its own default). #4561 fixed one filer only;
this is the shared fix (RCA wiki/rca/ filer-clock-no-route-label).
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from part_of import PART_OF_RE  # noqa: E402  #4962: one parser


def p0_card(state_dir=None):
    """Card number in STATE_DIR/P0, or None (no file, bad JSON)."""
    st = state_dir or os.environ.get("STATE_DIR") or os.path.join(
        os.environ.get("XDG_STATE_HOME") or
        os.path.expanduser("~/.local/state"), "claude-setup")
    try:
        with open(os.path.join(st, "P0")) as f:
            return int(json.load(f)["card"])
    except (OSError, ValueError, TypeError, KeyError, AttributeError):
        return None


def route_label(text, labels_of=None, state_dir=None):
    """'p0-of-N' or None. TEXT: the card title and body. LABELS_OF: a
    function card number -> list of label names (None: no lookup)."""
    p0 = p0_card(state_dir)
    if p0 is None:
        return None
    want = "p0-of-%d" % p0
    for m in PART_OF_RE.finditer(text or ""):
        n = int(m.group(1))
        if n == p0:
            return want
        try:
            if labels_of and want in (labels_of(n) or []):
                return want
        except Exception:
            pass  # fail open: no label, never a crash
    return None


def user_labels(state_dir=None):
    """#4960: labels for a user-key card: P1 always, plus p0-of-N while
    the P0 file names card N, so the router does not hold it behind the
    P0. P1 is not P0: a real P0 card still comes first."""
    p0 = p0_card(state_dir)
    return ["P1"] + (["p0-of-%d" % p0] if p0 is not None else [])
