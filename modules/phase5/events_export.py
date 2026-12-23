"""Hub events file for tools/phase5-measure (#2151, part of #1728).

phase5-measure reads one JSON object per line {type, at, data}. This module
builds that file from what already exists:
  journal entries, task "phase5-events": entry type = event type, body =
      data, at = entry at. Units record facts (reply_sent, user_wait,
      user_done, switch_flip, break_glass, ...) with POST /journal.
  secretary.db (opened read-only, never written; #2159):
      each items row of a USER_KINDS kind (the user wrote to us, #2254):
      msg_in{key=ID} and user_wait{item="iID"} at created, user_done at
      closed_at. On the PR repo (PUBLIC_REPO) an issue/comment/edit counts
      only with a "[user" body tag (worker reports are untagged). Other kinds (alert, review, reminder...) are the system's.
      reply_sent{key=outbox.item} at outbox.sent_at (asks with item NULL
      are skipped);
      ask_wait{item="oID"} at the sent time of an ask (outbox row with
      an "<!-- ask:" marker); ask_done{item} at the first items row
      on the same repo+issue created after the ask (the user answered).
      Asks are the system waiting on the user: not in user_age (#2254).
  pending-moves.jsonl (STATE, written by pending_moves.py, #2168): a card
      entering the board column "Pending approval" = ask_wait{item=
      "p<card>-<enter time>"}; leaving = ask_done with the same item.
      No leave line yet: the wait stays open.
  secretary-routed.log lines "TS routed item ID (kind) on #N to W":
      msg_in{key=ID} at TS (the inbound item the reply is measured from).
Re-running never duplicates: the file is merged with its old lines and each
distinct line is kept once, sorted by time. Written atomically.
Default path: STATE/phase5-events.jsonl (STATE = $STATE_DIR or
~/.local/state/claude-setup); $PHASE5_EVENTS overrides it.
"""
import calendar
import json
import os
import re
import sqlite3
import time

JOURNAL_TASK = "phase5-events"
# Item kinds the user writes (tools/secretary): GitHub issue/comment/edit,
# comms-app chat and sketch. The rest of LOCAL_KINDS, review and reminder
# are made by the system. A new user kind must be added here (#2254).
USER_KINDS = ("issue", "comment", "edit", "chat", "sketch")
# On the PR repo (PUBLIC_REPO, board.env) worker PR reports land as untagged
# owner comments: there an issue/comment/edit is the user's only when its
# body starts with a "[user" tag. Board-repo items, chat, sketch: as is.
PR_REPO_KINDS = ("issue", "comment", "edit")
USER_TAG = "[user"


def public_repo():
    """PUBLIC_REPO from env, else from $BOARD_CONFIG (board.env); "" = none."""
    r = os.environ.get("PUBLIC_REPO", "")
    p = os.environ.get("BOARD_CONFIG", os.path.expanduser("~/.config/claude-setup/board.env"))
    try:
        for line in open(p, encoding="utf-8"):
            if not r and line.startswith("PUBLIC_REPO="):
                r = line.split("=", 1)[1].strip().strip('"')
    except OSError:
        pass
    return r


def is_user_item(kind, repo, body, pr_repo):
    if kind not in USER_KINDS:
        return False
    if pr_repo and repo == pr_repo and kind in PR_REPO_KINDS:
        return (body or "").lstrip().startswith(USER_TAG)
    return True
ROUTED_RX = re.compile(r"^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ) routed item (\S+) ")


def state_dir():
    return os.environ.get("STATE_DIR") or os.path.expanduser("~/.local/state/claude-setup")


def default_path():
    return os.environ.get("PHASE5_EVENTS") or os.path.join(state_dir(), "phase5-events.jsonl")


def from_journal(entries):
    return [{"type": e["type"], "at": int(e["at"]), "data": e.get("body") or {}}
            for e in entries if e.get("task") == JOURNAL_TASK]


def from_secretary_log(lines):
    out = []
    for l in lines:
        m = ROUTED_RX.match(l)
        if m:
            at = calendar.timegm(time.strptime(m.group(1), "%Y-%m-%dT%H:%M:%SZ"))
            out.append({"type": "msg_in", "at": at, "data": {"key": m.group(2)}})
    return out


def _iso(t):
    try:
        return calendar.timegm(time.strptime(t, "%Y-%m-%dT%H:%M:%SZ"))
    except (TypeError, ValueError):
        return None


def from_secretary_db(db_path):
    """reply_sent, user_wait, user_done events; [] if there is no DB."""
    if not db_path or not os.path.exists(db_path):
        return []
    c = sqlite3.connect("file:%s?mode=ro" % db_path, uri=True)
    out = []
    try:
        q = ",".join("?" * len(USER_KINDS))
        cols = [r[1] for r in c.execute("PRAGMA table_info(items)")]
        body = "body" if "body" in cols else "NULL"
        rcol = "repo" if "repo" in cols else "NULL"  # v1 queues: no repo
        pr = public_repo()
        for iid, created, closed, kind, repo, text in c.execute(
                "SELECT id, created, closed_at, kind, %s, %s FROM items WHERE kind IN (%s)"
                " ORDER BY id" % (rcol, body, q), USER_KINDS).fetchall():
            if not is_user_item(kind, repo, text, pr):
                continue
            at = _iso(created)
            if at is None:
                continue
            out.append({"type": "msg_in", "at": at, "data": {"key": str(iid)}})
            out.append({"type": "user_wait", "at": at, "data": {"item": "i%d" % iid}})
            done = _iso(closed)
            if done is not None:
                out.append({"type": "user_done", "at": max(done, at), "data": {"item": "i%d" % iid}})
        for oid, item, issue, body, created, sent, repo in c.execute(
                "SELECT id, item, issue, body, created, sent_at, repo FROM outbox"
                " WHERE sent_at IS NOT NULL ORDER BY id").fetchall():
            at = _iso(sent)
            if at is None:
                continue
            if item is not None:
                out.append({"type": "reply_sent", "at": at, "data": {"key": str(item)}})
            elif "<!-- ask:" in (body or ""):
                k = "o%d" % oid
                out.append({"type": "ask_wait", "at": at, "data": {"item": k}})
                r = c.execute("SELECT MIN(created) FROM items WHERE issue=? AND created>?"
                              " AND COALESCE(repo,'')=COALESCE(?,'')",
                              (issue, created, repo)).fetchone()
                done = _iso(r[0]) if r and r[0] else None
                if done is not None:
                    out.append({"type": "ask_done", "at": max(done, at), "data": {"item": k}})
    finally:
        c.close()
    return out


def from_pending_moves(lines):
    """ask_wait / ask_done from pending-moves.jsonl lines (#2168)."""
    out, open_at = [], {}
    rows = []
    for l in lines:
        try:
            r = json.loads(l)
            rows.append((int(r["at"]), r["move"] == "leave", int(r["card"])))
        except (ValueError, KeyError, TypeError):
            continue
    for at, leave, card in sorted(rows):
        if not leave:
            open_at[card] = at
            out.append({"type": "ask_wait", "at": at,
                        "data": {"item": "p%d-%d" % (card, at)}})
        elif card in open_at:
            k = "p%d-%d" % (card, open_at.pop(card))
            out.append({"type": "ask_done", "at": at, "data": {"item": k}})
    return out


def _line(e):
    return json.dumps(e, sort_keys=True, separators=(",", ":"))


def merge(old_lines, events):
    """Sorted, de-duplicated lines of old + new events."""
    seen = {_line(json.loads(l)) for l in old_lines if l.strip()}
    seen |= {_line(e) for e in events}
    return sorted(seen, key=lambda l: (json.loads(l)["at"], l))


def export(path, entries, log_lines, db_path=None, move_lines=()):
    old = open(path, encoding="utf-8").read().splitlines() if os.path.exists(path) else []
    lines = merge(old, from_journal(entries) + from_secretary_log(log_lines) + from_secretary_db(db_path)
                  + from_pending_moves(move_lines))
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write("".join(l + "\n" for l in lines))
    os.replace(tmp, path)
    return len(lines)
