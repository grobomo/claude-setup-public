"""Replies new: a clock tick makes hub reply tasks (card MQ, part of #1728).

Plan: wiki/decisions/0231-replies-new-tick-not-ingest.md.
Under replies new the secretary gives comment and issue items to no
manager, the shadow tick runs only in shadow and nothing runs ingest, so
a user comment would get no reply task. tick(...) fills that gap:
  1. does nothing unless the replies switch is new or retired;
  2. for each waiting, due item of HUB_KINDS (any age): live.reply_task,
     the same call and key (reply-ID) as the shadow tick;
  3. ends old reply deadlines, holds ready reply tasks and closes late
     cases of done or deferred items (shadow_tick functions, imported).
No drafts, no ledger rows. Never writes to GitHub, the board or the
secretary DB (opened read-only).   4. after the reply tasks: live.report_tasks (card MS, #1728), the reports
     the cutover stops (major-digest, weekly-process-note, qa-notes).
Returns Counts(tasks, ended, held, reports).
"""
import collections
import importlib.util
import os
import sqlite3
import time

_HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name, f):
    s = importlib.util.spec_from_file_location(name, os.path.join(_HERE, f))
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


shadow_tick = _load("shadow_tick", "shadow_tick.py")
live = shadow_tick.live
# Must equal HUB_KINDS in tools/secretary (the secretary cutover test checks
# that one against ingest KINDS). Not SHADOW_KINDS: that adds chat.
HUB_KINDS = ("comment", "issue")

Counts = collections.namedtuple("Counts", "tasks ended held reports")


def _stamp(now):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(now))


def read_waiting(db_path, now):
    """[{id, repo, number}] waiting, due HUB_KINDS items, DB read-only."""
    c = sqlite3.connect("file:%s?mode=ro" % db_path, uri=True)
    try:
        return [{"id": i, "repo": repo or "", "number": num or 0}
                for i, repo, num in c.execute(
                    "SELECT id, repo, issue FROM items WHERE status='waiting'"
                    " AND kind IN (%s) AND (due IS NULL OR due <= ?) ORDER BY id"
                    % ",".join("?" * len(HUB_KINDS)), HUB_KINDS + (_stamp(now),))]
    finally:
        c.close()


def tick(hub, db_path, now, state=None):
    if not live.cutover.is_new(live.PAIR, state):
        return Counts(0, 0, 0, 0)
    items = read_waiting(db_path, now)
    for item in items:
        live.reply_task(hub, item, now)
    reports = live.report_tasks(hub, now)  # card MS, #1728
    closed = shadow_tick.read_closed(db_path)
    ended = shadow_tick.end_old_reply_deadlines(hub, closed, now)
    held = shadow_tick.hold_done_reply_tasks(hub, closed)
    live.close_late_cases(hub, [], done_items=closed)
    return Counts(len(items), ended, held, len(reports))
