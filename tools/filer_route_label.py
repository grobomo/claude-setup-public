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
import re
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


def user_key_of(title, user_keys):
    """The dl- key when TITLE starts "KEY:" and KEY is a priority user key."""
    m = re.match(r"(dl-[0-9a-f]{8}):", str(title or ""))
    return m.group(1) if m and m.group(1) in user_keys else None


def user_label_gaps(rows, user_keys, state_dir=None):
    """#5107: {card: [missing labels]} for open, not Done priority user key
    cards lacking any user_labels() entry (P1, p0-of-N while a P0 is open)."""
    want = user_labels(state_dir)
    out = {}
    for r in rows:
        try:
            n = int(r["number"])
        except (KeyError, TypeError, ValueError):
            continue
        if (r.get("state") not in (None, "OPEN") or r.get("status") == "Done"
                or not user_key_of(r.get("title"), user_keys)):
            continue
        miss = [x for x in want if x not in (r.get("labels") or [])]
        if miss:
            out[n] = miss
    return out


def sweep(rows, adopt, user_keys=(), cap=10, budget=30, state_dir=None,
          add=None):
    """#5002: re-check open cards the filers missed (lesson 699: drive
    from the object). ROWS: cards-json rows. ADOPT(n, p0): add p0-of-p0
    to card n (raises on failure). A card is swept when open, not Done,
    not manager, with no worker-ok and no p0-of-* label, and its title
    (plus body, if the row has one) is "(part of #P0)" / part of a p0 card,
    or it is a priority user key (title "KEY: ..." with KEY in USER_KEYS,
    the #4960 rule). #5107: a user key card gets every user_labels() entry
    it lacks (P1 through ADD(n, label), p0-of-N through ADOPT), also with no
    P0 open (P1 only) and also when it already has a p0-of-* label or
    worker-ok. Returns (done, failed, left): card numbers labelled,
    failed, and not tried (CAP or BUDGET s used up). Idempotent: a labelled
    card is skipped next time."""
    import time
    p0 = p0_card(state_dir)
    gaps = user_label_gaps(rows, user_keys, state_dir) if add else {}
    if p0 is None and not gaps:
        return [], [], []
    labs = {}
    for r in rows:
        try:
            labs[int(r["number"])] = r.get("labels") or []
        except (KeyError, TypeError, ValueError):
            pass
    skip = ("manager", "worker-ok")
    todo = []
    for r in rows:
        try:
            n = int(r["number"])
        except (KeyError, TypeError, ValueError):
            continue
        ls = r.get("labels") or []
        if n in gaps:
            if n != p0 and "manager" not in ls:
                todo.append(n)
            continue
        if (p0 is None or n == p0 or r.get("state") not in (None, "OPEN")
                or r.get("status") == "Done"
                or any(x in skip or x.startswith("p0-of-") for x in ls)):
            continue
        title = str(r.get("title") or "")
        if user_key_of(title, user_keys) or route_label(
                title + "\n" + str(r.get("body") or ""), labs.get, state_dir):
            todo.append(n)
    done, failed, t0 = [], [], time.monotonic()
    for i, n in enumerate(todo):
        if len(done) + len(failed) >= cap or time.monotonic() - t0 > budget:
            return done, failed, todo[i:]
        try:
            for lab in gaps.get(n, ["p0-of-%s" % p0]):
                if lab.startswith("p0-of-"):
                    adopt(n, p0)
                else:
                    add(n, lab)
            done.append(n)
            labs[n] = labs.get(n, []) + gaps.get(n, ["p0-of-%d" % p0])
        except Exception:
            failed.append(n)
    return done, failed, []
