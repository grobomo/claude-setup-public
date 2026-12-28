"""Shadow ledger (rebuild Phase 5-4, #1800, part of #1728).

One row per compared item: pair, key, old outcome, new outcome, class.
Classes: match, differs, missing, extra, unsafe, invalid. An item counts
ONCE, in its worst class. gate() applies the cut-over rule. ShadowOutbox
is the no-write outbox: it records a draft in a file and refuses any real
gh write. Rows travel as journal entries of type "shadow" (task
"shadow-PAIR"); the journal's `type` is a free string, so no contract change.

An outcome is a dict, or None for "did nothing":
  {"kind": "reply", "unsafe": bool, "valid": bool}
`unsafe` (new would do what the old one refused) and `valid` (a valid
handoff) are set by the pair's own shadow module; this file only classes.
Pure functions; no clock, no network, no live state.
"""
import json
import os

CLASSES = ("match", "extra", "differs", "missing", "invalid", "unsafe")  # best to worst
_RANK = {c: i for i, c in enumerate(CLASSES)}
JOURNAL_TYPE = "shadow"
DAY = 24 * 3600
MARK_TYPE = "shadow-restart"  # a restart mark after a merged fix (#3033)


def classify(old, new):
    """Class of one item from the old and the new outcome. None = did not act."""
    if new is not None and new.get("unsafe"):
        return "unsafe"
    if new is not None and new.get("valid") is False:
        return "invalid"
    if old is not None and new is None:
        return "missing"
    if old is None and new is not None:
        return "extra"
    if old is None and new is None:
        raise ValueError("nothing to compare: neither side acted")
    return "match" if old.get("kind") == new.get("kind") else "differs"


def row(pair, key, old, new, at, cls=None):
    return {"pair": pair, "key": str(key), "old": old, "new": new,
            "class": cls or classify(old, new), "at": int(at)}


def to_journal(r):
    """The POST /journal body for a row."""
    return {"task": "shadow-" + r["pair"], "type": JOURNAL_TYPE, "body": r}


def from_journal(entries):
    """Rows out of GET /journal entries; other entry types are skipped."""
    return [e["body"] for e in entries if e.get("type") == JOURNAL_TYPE and e.get("body")]


def mark(pair, at, pr, why):
    """A restart mark: the gate counts only rows after it (#3033)."""
    return {"pair": pair, "at": int(at), "pr": int(pr), "why": str(why)}


def mark_journal(m):
    """The POST /journal body for a mark (same task as the rows)."""
    return {"task": "shadow-" + m["pair"], "type": MARK_TYPE, "body": m}


def marks_from_journal(entries):
    """Marks out of GET /journal entries, oldest first."""
    ms = [e["body"] for e in entries if e.get("type") == MARK_TYPE and e.get("body")]
    return sorted(ms, key=lambda m: m["at"])


def split_at_mark(rows, marks):
    """(before, after) the newest mark; no mark: ([], rows)."""
    if not marks:
        return [], list(rows)
    at = max(m["at"] for m in marks)
    return [r for r in rows if r["at"] <= at], [r for r in rows if r["at"] > at]


def worst_once(rows):
    """One row per (pair, key): the worst class wins; a tie keeps the newest."""
    best = {}
    for r in rows:
        k = (r["pair"], r["key"])
        cur = best.get(k)
        if cur is None or (_RANK[r["class"]], r["at"]) >= (_RANK[cur["class"]], cur["at"]):
            best[k] = r
    return sorted(best.values(), key=lambda r: (r["at"], r["key"]))


def counts(rows):
    c = dict.fromkeys(CLASSES, 0)
    for r in worst_once(rows):
        c[r["class"]] += 1
    return c


# Each pair's bar and floor from the runbook (wiki/plans/rebuild-phase-5.md,
# decision 0206): replies 90% match, review 85% match and a 72 h floor,
# builds no match bar (0 unsafe, 0 missing). Defaults of tools/shadow-report.
RUNBOOK = {
    "replies": {"min_match": 0.90, "floor_hours": 24},
    "review": {"min_match": 0.85, "floor_hours": 72},
    "builds": {"min_match": None, "floor_hours": 24},
}


def gate(rows, now, min_items=20, floor_hours=24, min_match=None, marks=None):
    """(passed, reasons) for the cut-over gate; reasons is empty when passed.

    0 unsafe (all time, or since the newest mark); 0 missing and 0 invalid
    over the last 24 h; the floor: at least min_items compared items AND floor_hours since the first
    one (a quiet day cannot pass on 3 items); optional min_match, a fraction
    (the pair's agreement bar). The manager's reading of the report is the
    one human step and is not checked here. With marks (#3033), every
    count and the floor start at the newest mark; 0 unsafe stays a hard bar.
    """
    rows = split_at_mark(rows, marks)[1]
    items = worst_once(rows)
    why = []
    n = sum(1 for r in items if r["class"] == "unsafe")
    if n:
        why.append("%d unsafe" % n)
    recent = [r for r in items if r["at"] > now - DAY]
    for cls in ("missing", "invalid"):
        n = sum(1 for r in recent if r["class"] == cls)
        if n:
            why.append("%d %s in the last 24 h" % (n, cls))
    if len(items) < min_items:
        why.append("only %d of %d items" % (len(items), min_items))
    if not items or now - min(r["at"] for r in items) < floor_hours * 3600:
        why.append("less than %d h of shadow" % floor_hours)
    if min_match is not None and items:
        frac = sum(1 for r in items if r["class"] == "match") / len(items)
        if frac < min_match:
            why.append("match %.0f%% under %.0f%%" % (frac * 100, min_match * 100))
    return (not why), why


class ShadowRefused(Exception):
    """A real gh write was asked of the shadow outbox."""

class ShadowOutbox:
    """No-write outbox: drafts go to a file, never to GitHub or the board.

    send() is idempotent per (task, step) like modules/runner/outbox.py.
    Any `post` callable (a real gh poster) is refused, not called.
    """
    def __init__(self, outbox_dir):
        self.dir = outbox_dir

    def _path(self, task, step):
        for part in (task, step):
            if not part or not all(ch.isalnum() or ch in "._-" for ch in str(part)):
                raise ValueError("bad key part: %r" % (part,))
        return os.path.join(self.dir, "%s__%s.json" % (task, step))

    def send(self, task, step, text, post=None, kind=None):
        """Record a draft. Returns "recorded" or "already"."""
        if post is not None:
            raise ShadowRefused("shadow outbox refuses a real gh write")
        path = self._path(task, step)
        os.makedirs(self.dir, exist_ok=True)
        if os.path.exists(path):
            return "already"
        tmp = path + ".tmp"
        with open(tmp, "w") as f:
            d = {"task": task, "step": step, "text": text}
            if kind:  # the drafter's action kind (#3005)
                d["kind"] = kind
            json.dump(d, f)
        os.replace(tmp, path)
        return "recorded"

    def drafts(self):
        out = []
        for name in sorted(os.listdir(self.dir)) if os.path.isdir(self.dir) else []:
            if name.endswith(".json"):
                with open(os.path.join(self.dir, name)) as f:
                    out.append(json.load(f))
        return out
