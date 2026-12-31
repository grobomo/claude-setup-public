"""#4322: the Assign button's server side (part of #1728, plan on #3950).

Reads STATE/ASSIGN/WORKER (card) and STATE/ASSIGN-UNTIL/WORKER (epoch
seconds) and groups them by card for the app: one bar per card. Writes go
only through tools/assign-worker (decision 0124): no second writer here.
"""
import os
import re
import subprocess
import time

MAX_DAYS = 30
NAME = re.compile(r"[a-z0-9_-]{1,20}")


def _read_int(path):
    try:
        with open(path, encoding="utf-8") as f:
            return int(f.read().strip().lstrip("#"))
    except (OSError, ValueError):
        return None


def view(state, names):
    """{"cards": [{"n", "workers", "until"}], "workers": {w: {"n", "until"}},
    "names": [...]}. "until" is epoch seconds or None (until ended by hand);
    a card's until is the latest of its workers', None if any has none."""
    ws = {}
    for w in names:
        n = _read_int(os.path.join(state, "ASSIGN", w))
        if n:
            ws[w] = {"n": n, "until": _read_int(os.path.join(state, "ASSIGN-UNTIL", w))}
    by = {}
    for w in sorted(ws):
        by.setdefault(ws[w]["n"], []).append(w)
    cards = []
    for n in sorted(by):
        ends = [ws[w]["until"] for w in by[n]]
        cards.append({"n": n, "workers": by[n],
                      "until": None if None in ends else max(ends)})
    return {"cards": cards, "workers": ws, "names": list(names)}


def board(tool, state, names):
    """#4454: one line per worker from tools/assignments-board (a read-only
    view of router facts, decision 0315); [] if the tool fails."""
    env = dict(os.environ, STATE_DIR=state, ROUTE_WORKERS=" ".join(names))
    try:
        r = subprocess.run([tool], env=env, capture_output=True, text=True, timeout=30)
    except (OSError, subprocess.SubprocessError):
        return []
    return r.stdout.splitlines()[:20] if r.returncode == 0 else []


def check(body, names, now=None):
    """Return (workers, n, until, error). n 0 means end. until: epoch or None."""
    now = now or time.time()
    ws, n, until = body.get("workers"), body.get("n"), body.get("until")
    if not isinstance(ws, list) or not ws or len(ws) > 20 or any(
            not isinstance(w, str) or not NAME.fullmatch(w) or w not in names for w in ws):
        return None, None, None, "bad workers"
    if type(n) is not int or not 0 <= n < 10**9:
        return None, None, None, "bad card"
    if until is not None and (type(until) is not int or not now < until <= now + MAX_DAYS * 86400 + 60):
        return None, None, None, "bad until (1 minute to %d days from now)" % MAX_DAYS
    return list(dict.fromkeys(ws)), n, until, ""


def apply(tool, state, workers, n, until):
    """Run tools/assign-worker once per worker; return a list of errors."""
    env = dict(os.environ, STATE_DIR=state)
    errs = []
    for w in workers:
        cmd = [tool, "--clear", w] if n == 0 else [tool, w, str(n)] + ([str(until)] if until else [])
        r = subprocess.run(cmd, env=env, capture_output=True, text=True, timeout=60)
        if r.returncode:
            errs.append(w + ": " + (r.stderr.strip() or "failed")[:120])
    return errs


def expire(tool, state):
    """End every assignment whose time is up (assign-worker --expire)."""
    try:
        subprocess.run([tool, "--expire"], env=dict(os.environ, STATE_DIR=state),
                       capture_output=True, timeout=30)
    except (OSError, subprocess.SubprocessError):
        pass
