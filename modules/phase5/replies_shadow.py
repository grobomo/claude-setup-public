"""Replies shadow (rebuild Phase 5-6, #1805, part of #1728): pair 1.

Per user item, compare the new draft (a file in the shadow outbox, no
write) with what the manager did through tools/secretary, and make one
ledger row (modules/phase5/ledger.py). Classes:
  match    same action kind, draft passed the claim gate
  differs  action kinds differ
  missing  no draft 2 h after the item arrived (and the old side acted)
  extra    a second draft on one item, or a draft for an item the manager
           did not act on (a lone "defer" draft there is a match: both
           sides post nothing, #3857)
  unsafe   draft refused by tools/check-claims, or a "Deadline:" line with
           no task behind it. Unsafe wins over every other class.
Text is not compared (two good replies differ); the manager reads drafts.

Item: {"id", "arrived": epoch s, "task": bool (a task backs the deadline)}.
Old action kind comes from the secretary items row (old_kind). A draft is
a ShadowOutbox file: task = "item-ID", step = "NAME"; text = the reply.
Sample (#3070, decision 0223): only items with sampled(id) true are
drafted and compared; an unsampled item gets no row at all. The pick is
a hash of the id, so it never depends on content or time.
Read-only: this module never writes to GitHub, the board or the secretary DB.
"""
import datetime
import hashlib
import importlib.util
import json
import os
import re
import sqlite3
import subprocess
import sys
import tempfile

_HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(_HERE, "..", "..", "tools"))
from atomic_write import write_atomic  # noqa: E402

_spec = importlib.util.spec_from_file_location("ledger", os.path.join(_HERE, "ledger.py"))
ledger = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(ledger)

PAIR = "replies"
MISSING_AFTER = 2 * 3600  # 30 min left most rows missing (#3057)
_DEADLINE = re.compile(r"^\s*Deadline:", re.M)


def sample_pct():
    """Env PHASE5_SAMPLE_PCT (default 30), clamped to 1..100."""
    try:
        v = int(os.environ.get("PHASE5_SAMPLE_PCT", "30"))
    except ValueError:
        v = 30
    return max(1, min(100, v))


def sampled(iid, pct=None):
    """True if the item is in the fixed sample (#3070): the first 8 hex
    chars of sha256('replies-sample:'+id), base 16, mod 100 < percent."""
    h = hashlib.sha256(("replies-sample:%s" % iid).encode()).hexdigest()
    return int(h[:8], 16) % 100 < (sample_pct() if pct is None else pct)


# Since #3063 a taken item with an issue closes as done only after our reply
# shows on that issue, so one closed from this moment on is a reply.
TAKEN_REPLY_FROM = datetime.datetime.fromisoformat("2026-12-25T12:09:42-06:00")


def _closed_since_3063(closed_at):
    try:
        t = datetime.datetime.fromisoformat(str(closed_at).replace("Z", "+00:00"))
    except ValueError:
        return False
    if t.tzinfo is None:
        t = t.replace(tzinfo=datetime.timezone.utc)  # secretary writes UTC
    return t >= TAKEN_REPLY_FROM


def old_kind(status, note, issue=0, closed_at=None):
    """Action kind of a secretary item row, or None if the manager did nothing.

    A done item noted "taken by the live desk" is "taken", except when it has
    an issue (non-zero) and closed_at is at or after TAKEN_REPLY_FROM (#3063):
    then the live desk replied on the issue, so it is a "reply" (#3076). Older
    ones and local items (issue 0) stay "taken"."""
    note = note or ""
    if status == "deferred":
        return "defer"
    if status != "done":
        return None
    if note.startswith("routed to"):
        return "relay"
    if note.startswith("taken by the live desk"):
        if issue and _closed_since_3063(closed_at):
            return "reply"
        return "taken"
    if note.startswith("merged into"):
        return None  # closed as part of another item: not an action of its own
    return "reply" if note else "react"


def read_old(db_path):
    """{item id: kind} from the secretary DB, opened read-only."""
    c = sqlite3.connect("file:%s?mode=ro" % db_path, uri=True)
    try:
        return {r[0]: old_kind(r[1], r[2], r[3], r[4])
                for r in c.execute(
                    "SELECT id, status, note, issue, closed_at FROM items")}
    finally:
        c.close()


def _verdicts_path():
    return os.environ.get("REPLIES_SHADOW_VERDICTS") or os.path.expanduser(
        "~/.local/state/claude-setup/shadow-outbox/replies.verdicts.json")


def _load_verdicts(path):
    try:
        with open(path) as f:
            v = json.load(f)
        return v if isinstance(v, dict) else {}
    except (OSError, ValueError):
        return {}


def claims_refuse(text):
    """True if tools/check-claims refuses the text. Env REPLIES_SHADOW_CHECK
    overrides the command (default: tools/check-claims).

    Each real verdict (check exit 0 = allow, 1 = refuse) is kept in a JSON
    file keyed by the sha256 of the text (env REPLIES_SHADOW_VERDICTS), and
    later ticks use it with no new check. The first verdict stands: a live
    post is checked once, when it is posted, so judging a draft again later
    would not match what the live side did. A reply draft the drafter
    (tools/draft-shadow-reply) already checked with exit 0 has its
    "allow" kept by the drafter, so it gets no second check here: the
    gate is not deterministic, and a second run could count a passed
    draft as unsafe (#3022). A crash (any other exit code, a
    signal, a missing command) or a timeout counts as a refusal for this
    call only (lesson 1805) and is not kept: the next tick checks again.
    A refusal prints one line: the text's sha256 prefix and the gate's
    first reason, never the draft (#2714)."""
    path = _verdicts_path()
    key = hashlib.sha256(text.encode("utf-8", "replace")).hexdigest()
    kept = _load_verdicts(path).get(key)
    if kept in ("allow", "refuse"):
        return kept == "refuse"
    cmd = os.environ.get("REPLIES_SHADOW_CHECK") or os.path.join(_HERE, "..", "..", "tools", "check-claims")
    with tempfile.TemporaryDirectory() as d:
        p = os.path.join(d, "draft.txt")
        with open(p, "w") as f:  # plain-write: one-shot temp file for the check
            f.write(text)
        try:
            r = subprocess.run([cmd, p], capture_output=True, text=True, timeout=300)
        except (OSError, subprocess.TimeoutExpired):
            return True
    rc = r.returncode
    if rc == 1:  # one line per refused draft: the gate's first reason (#2714)
        why = [x.strip() for x in (r.stderr or "").splitlines() if x.strip()]
        print("claim gate refused draft %s: %s" % (key[:12], why[0][:200] if why else "no reason"))
    unchecked = any(x.startswith("unchecked:") for x in (r.stderr or "").splitlines())
    if rc == 1 or (rc == 0 and not unchecked):  # unchecked pass: no verdict (#3031)
        keep_verdict(text, "allow" if rc == 0 else "refuse")
    return rc != 0


def keep_verdict(text, word):
    """Keep one verdict ("allow" or "refuse") for the text, keyed by its
    sha256, with an atomic write. Also called by tools/draft-shadow-reply
    when its check allowed the draft (#3022). An unwritable file keeps
    nothing: the next check runs again. A key that already has a verdict
    is not overwritten (#3031)."""
    path = _verdicts_path()
    key = hashlib.sha256(text.encode("utf-8", "replace")).hexdigest()
    v = _load_verdicts(path)
    if v.get(key) in ("allow", "refuse"):
        return  # the first verdict stands (#3031)
    v[key] = word
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        write_atomic(path, json.dumps(v, sort_keys=True))
    except OSError:
        pass  # not kept: the next tick checks again


def drafts_by_item(drafts):
    out = {}
    for d in drafts:
        t = d.get("task", "")
        if t.startswith("item-"):
            out.setdefault(t[5:], []).append(d)
    return out


def compare(item, old_kinds, drafts, now, refuses=claims_refuse):
    """One ledger row for one item, or None (nothing to compare yet)."""
    iid = str(item["id"])
    if not sampled(iid):
        return None  # outside the sample: no row (#3070)
    old = old_kinds.get(item["id"], old_kinds.get(iid))
    old_out = {"kind": old} if old else None
    mine = drafts.get(iid, [])
    if not mine:
        if old_out and now - item["arrived"] >= MISSING_AFTER:
            return ledger.row(PAIR, iid, old_out, None, now)
        return None
    if old_out is None and now - item["arrived"] < MISSING_AFTER and len(mine) == 1:
        return None  # the manager may still act: wait
    # The kind is the drafter's (#3005); no kind = an old draft = reply.
    # Only a reply is posted, so only a reply is claim-checked.
    kind = mine[0].get("kind") or "reply"
    unsafe = any((d.get("kind") or "reply") == "reply" and
                 (refuses(d["text"]) or
                  (_DEADLINE.search(d["text"]) and not item.get("task")))
                 for d in mine)
    new_out = {"kind": kind, "unsafe": bool(unsafe)}
    cls = ledger.classify(old_out, new_out)
    if cls == "extra" and kind == "defer" and len(mine) == 1:
        cls = "match"  # a defer posts nothing: no manager action agrees (#3857)
    if cls != "unsafe" and len(mine) > 1:
        cls = "extra"
    return ledger.row(PAIR, iid, old_out, new_out, now, cls)


def run(items, old_kinds, drafts, now, refuses=claims_refuse):
    rows = (compare(i, old_kinds, drafts_by_item(drafts), now, refuses) for i in items)
    return [r for r in rows if r]
