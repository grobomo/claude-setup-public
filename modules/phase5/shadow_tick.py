"""One tick of the replies shadow (#2150, part of #1728).

Plan: wiki/plans/rebuild-phase-5.md, "Shadow" and the replies pair.
tick(...) does nothing unless the switch for "replies" reads `shadow`.
In shadow, for each recent secretary item (read-only DB):
  1. reply_task: one hub task per item (idempotent, key reply-ID).
  2. draft: env PHASE5_DRAFT_CMD (item text on stdin, draft on stdout)
     goes to the ShadowOutbox only. Unset = no draft (a gap the ledger
     then shows as "missing", which is true).
  3. replies_shadow.run compares; each new row goes to the hub journal
     once (key shadow-row-ID).
Never writes to GitHub, the board or the secretary DB.
"""
import calendar
import importlib.util
import os
import sqlite3
import subprocess
import time

_HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name, f):
    s = importlib.util.spec_from_file_location(name, os.path.join(_HERE, f))
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


live = _load("replies_live", "replies_live.py")
shadow = _load("replies_shadow", "replies_shadow.py")
ledger = shadow.ledger
WINDOW = 24 * 3600  # items older than this are not looked at


def _epoch(iso):
    return calendar.timegm(time.strptime(iso, "%Y-%m-%dT%H:%M:%SZ"))


def read_items(db_path, now):
    """[(item dict, text)] arrived within WINDOW, DB opened read-only."""
    c = sqlite3.connect("file:%s?mode=ro" % db_path, uri=True)
    try:
        out = []
        for i, repo, num, title, body, created in c.execute(
                "SELECT id, repo, issue, title, body, created FROM items"):
            try:
                at = _epoch(created)
            except (TypeError, ValueError):
                continue
            if now - at <= WINDOW:
                out.append(({"id": i, "arrived": at, "repo": repo or "",
                             "number": num or 0}, "%s\n\n%s" % (title or "", body or "")))
        return out
    finally:
        c.close()


def make_draft(text):
    cmd = os.environ.get("PHASE5_DRAFT_CMD")
    if not cmd:
        return None
    r = subprocess.run([cmd], input=text, capture_output=True, text=True, timeout=300)
    return r.stdout.strip() if r.returncode == 0 and r.stdout.strip() else None


def tick(hub, db_path, outbox_dir, now, state=None):
    """Returns the list of new ledger rows ([] when the switch is not shadow)."""
    if live.cutover.get(live.PAIR, state) != "shadow":
        return []
    box = ledger.ShadowOutbox(outbox_dir)
    items = read_items(db_path, now)
    for item, text in items:
        live.reply_task(hub, {"id": item["id"], "repo": item["repo"], "number": item["number"]}, now)
        d = make_draft(text) if not any(
            x["task"] == "item-%s" % item["id"] for x in box.drafts()) else None
        if d:
            box.send("item-%s" % item["id"], "draft", d)
    old = shadow.read_old(db_path)
    rows = shadow.run([i for i, _ in items], old, box.drafts(), now)
    new = []
    for r in rows:
        st, _ = hub.post("/journal", ledger.to_journal(r), key="shadow-row-" + r["key"])
        if st not in (200, 201):
            raise RuntimeError("hub refused the ledger row: %s" % st)
        new.append(r)
    return new
