"""flag_retry: retry a flagged card once when the flag is transient (#1325).

Standalone module (part a of #1138); the router uses it in part b.
  is_transient(text)   True if a FLAG text names a transient cause
  record(path, n, now) remember card n's FIRST transient flag
  due(path, now, wait) cards flagged >= wait seconds ago, not retried
  mark_retried(path, n) card n had its one retry (never due again)
State: one JSON file {card: {"at": t, "retried": bool}}, 0600,
written atomically. Missing or corrupt file reads as empty.
"""
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from atomic_write import write_atomic  # noqa: E402

_TRANSIENT = re.compile(
    r"time(?:d)?[ -]?out|rate[ -]?limit|\b429\b"
    r"|(?:gh|github|http)\b[^.\n]{0,20}\b5(?:00|02|03|04)\b"
    r"|\b5(?:00|02|03|04)\b[^.\n]{0,20}\b(?:gh|github|http)"
    r"|merge conflict", re.I)


def is_transient(text):
    return bool(_TRANSIENT.search(text or ""))


def _load(path):
    try:
        with open(path) as f:
            d = json.load(f)
    except (OSError, ValueError):
        return {}
    return d if isinstance(d, dict) else {}


def _save(path, state):
    write_atomic(path, json.dumps(state, sort_keys=True))
    os.chmod(path, 0o600)


def record(path, card, now):
    state = _load(path)
    k = str(card)
    if k in state:
        return
    state[k] = {"at": now, "retried": False}
    _save(path, state)


def due(path, now, wait=1800):
    out = []
    for k, v in _load(path).items():
        try:
            if not v["retried"] and now - v["at"] >= wait:
                out.append(int(k))
        except (KeyError, TypeError, ValueError):
            continue
    return sorted(out)


def mark_retried(path, card):
    state = _load(path)
    k = str(card)
    state[k] = {"at": state.get(k, {}).get("at", 0), "retried": True}
    _save(path, state)
