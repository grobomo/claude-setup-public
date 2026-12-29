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
  journal entries type "cutover" (task "cutover:PAIR", tools/cutover):
      switch_flip{pair, word=body.to} at body.at (#3034).
  journal entries type "break_glass" (task "cutover:PAIR", cutover.guard,
      #3304): break_glass{pair} at body.at (#3314, part of #1728).
  hub GET /events (EVENTS_PAGE rows a page, from OUT.cursor on, #3034, #3312):
      task.created task_ready; task.claimed task_started + lease_start;
      lease.released/expired, task.completed lease_end; case.opened/closed
      pain_open/pain_close. See HUB_MAPPED and UNSOURCED below.
  secretary-routed.log lines "TS routed item ID (kind) on #N to W":
      msg_in{key=ID} at TS (the inbound item the reply is measured from).
Re-running never duplicates: the file is merged with its old lines and each
distinct line is kept once, sorted by time. Written atomically.
Old o and p user lines are renamed to ask lines (#2254, #3161).
Default path: STATE/phase5-events.jsonl (STATE = $STATE_DIR or
~/.local/state/claude-setup); $PHASE5_EVENTS overrides it.
"""
import bisect
import calendar
import json
import os
import re
import sqlite3
import sys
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
    out = []
    for e in entries:
        if e.get("task") == JOURNAL_TASK:
            out.append({"type": e["type"], "at": int(e["at"]), "data": e.get("body") or {}})
        elif e.get("type") == "cutover" and str(e.get("task", "")).startswith("cutover:"):
            b = e.get("body") or {}  # tools/cutover journals a flip (#3034)
            pair, word = b.get("pair"), b.get("to")
            if pair and word:
                out.append({"type": "switch_flip", "at": int(b.get("at") or e["at"]),
                            "data": {"pair": pair, "word": word}})
        elif e.get("type") == "break_glass" and str(e.get("task", "")).startswith("cutover:"):
            b = e.get("body") or {}  # cutover.guard journals each use (#3304, #1728)
            pair = b.get("pair") or str(e["task"])[len("cutover:"):]
            if pair:
                out.append({"type": "break_glass", "at": int(b.get("at") or e["at"]),
                            "data": {"pair": pair}})
    return out


# Measure types the exporter fills from hub events (#3034, decision 0218).
HUB_MAPPED = ("task_ready", "task_started", "lease_start", "lease_end", "pain_open", "pain_close")
# Measure types with no source yet; the README lists the same (a test checks both).
# verdict_ok: the hub verdict event holds only verdict_id (no verdict, no pr).
# merged, watchdog_restart: no writer at all. break_glass comes from the
# journal since #3314 (part of #1728).
# pain_open owner: the hub event holds only case_id, so the owner comes from
# the hub case list (GET /cases): the case's owner, else the pain catalog's
# owner for its kind (as modules/pain/storm.py). A case not in the list has
# no owner and day_verdict skips it (#3303). Lease events use the agent as slot.
UNSOURCED = ("verdict_ok", "merged", "watchdog_restart")
# Manager-wait meter (#4067, RCA 0037, next to user_wait, decision 0181):
# the system waiting on the manager. data.item names what waits (a PR,
# flag or item); manager_done with the same item closes it. Today they
# come in as journal entries (task phase5-events, from_journal); readers
# of review labels, merge-sweep alerts and flags are follow-ups.
# modules/pain/detect-manager-wait reads them.
MANAGER_TYPES = ("manager_wait", "manager_done")
PAIRS = ("replies", "review", "builds")


CATALOG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "pain", "catalog.json")


def case_owners(cases, catalog_path=CATALOG):
    """case id -> owner role, from hub /cases rows {id, kind, owner, ...}."""
    with open(catalog_path, encoding="utf-8") as f:
        cat = json.load(f)
    return {c["id"]: c.get("owner") or (cat["kinds"].get(c.get("kind")) or cat["unknown_kind"])["owner"]
            for c in cases}


def from_hub_events(events, cases=(), leases=None):
    """Measure events from hub /events rows {id, type, at, agent, data};
    cases (hub /cases rows) give each pain_open its owner. leases (lease id
    -> claiming agent, from the cursor) is updated in place: a claim adds,
    an end removes, so a lease claimed in an earlier run still gets its
    slot (#3312, part of #1728)."""
    out = []
    owner = {} if leases is None else leases
    case_owner = case_owners(cases) if cases else {}
    rows = sorted(events, key=lambda r: r["id"])
    for r in rows:
        t, d, at = r["type"], r.get("data") or {}, int(r["at"])
        if t == "task.claimed" and "lease_id" in d:
            owner[d["lease_id"]] = r["agent"]
        if t == "task.created":
            out.append({"type": "task_ready", "at": at, "data": {"task": d.get("task_id")}})
        elif t == "task.claimed":
            out.append({"type": "task_started", "at": at, "data": {"task": d.get("task_id")}})
            out.append({"type": "lease_start", "at": at, "data": {"slot": r["agent"]}})
        elif t in ("lease.released", "lease.expired", "task.completed"):
            slot = owner.pop(d.get("lease_id"), None)
            if slot:
                out.append({"type": "lease_end", "at": at, "data": {"slot": slot}})
        elif t == "case.opened":
            data = {"case": d.get("case_id")}
            if case_owner.get(data["case"]):
                data["owner"] = case_owner[data["case"]]
            out.append({"type": "pain_open", "at": at, "data": data})
        elif t == "case.closed":
            out.append({"type": "pain_close", "at": at, "data": {"case": d.get("case_id")}})
    return out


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


def _items_by_issue(c):
    """{(issue, repo or ''): sorted created texts}, read in one SELECT (#3039).
    Replaces one MIN(created) query per ask: items.issue has no index, so
    each of those scanned the whole table (13k asks: > 60 s)."""
    by = {}
    for issue, repo, created in c.execute(
            "SELECT issue, COALESCE(repo,''), created FROM items"
            " WHERE issue IS NOT NULL AND typeof(created)='text'"
            " ORDER BY 1, 2, 3"):
        by.setdefault((issue, repo), []).append(created)
    return by


def _first_after(by, issue, repo, created):
    """Same as SELECT MIN(created) FROM items WHERE issue=? AND created>?
    AND COALESCE(repo,'')=COALESCE(?,''), from the _items_by_issue map."""
    if issue is None or not isinstance(created, str):
        return None
    rows = by.get((issue, repo or ""), [])
    i = bisect.bisect_right(rows, created)
    return rows[i] if i < len(rows) else None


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
        later = None  # read on the first ask: old dbs have no items.issue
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
                if later is None:
                    later = _items_by_issue(c)
                first = _first_after(later, issue, repo, created)
                done = _iso(first) if first else None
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


OLD_ASK = {"user_wait": "ask_wait", "user_done": "ask_done"}


def rename_old(old_lines):
    """Old user_wait/user_done lines with an o or p item (asks from before
    #2254) become ask_wait/ask_done; at and data are kept (#3161)."""
    out = []
    for l in old_lines:
        if l.strip():
            e = json.loads(l)
            item = str((e.get("data") or {}).get("item", ""))
            if e.get("type") in OLD_ASK and item[:1] in ("o", "p"):
                e["type"] = OLD_ASK[e["type"]]
                l = _line(e)
        out.append(l)
    return out


def export(path, entries, log_lines, db_path=None, move_lines=(), hub_events=(), hub_cases=(), leases=None):
    old = open(path, encoding="utf-8").read().splitlines() if os.path.exists(path) else []
    lines = merge(rename_old(old), from_journal(entries) + from_secretary_log(log_lines) + from_secretary_db(db_path)
                  + from_pending_moves(move_lines) + from_hub_events(hub_events, hub_cases, leases))
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write("".join(l + "\n" for l in lines))
    os.replace(tmp, path)
    return len(lines)


# Hub events this export maps; all others (mostly lease.heartbeat) are
# dropped as each page arrives (#3312, part of #1728).
HUB_TYPES = ("task.created", "task.claimed", "lease.released", "lease.expired",
             "task.completed", "case.opened", "case.closed")
EVENTS_PAGE = 1000  # = hub EVENTS_MAX (modules/hub/routes.py), the largest page


EXPORT_PASS_MAX_S = 100  # default seconds a run may page hub /events (#3501)


def pass_budget():
    """Seconds for one paging pass: $EXPORT_PASS_MAX_S, else 100."""
    try:
        return float(os.environ.get("EXPORT_PASS_MAX_S", EXPORT_PASS_MAX_S))
    except ValueError:
        return float(EXPORT_PASS_MAX_S)


def fetch_hub_events(get, after=0, limit=EVENTS_PAGE, budget=None):
    """Mapped hub events after id `after`, oldest first, and the last id
    seen: get(path) -> (status, body). Only HUB_TYPES rows are kept, so
    memory holds the mapped rows, not the 1M heartbeats (#3312).
    Paging stops once `budget` seconds (default pass_budget()) are spent:
    the rows read are returned with the last id read, so the next run
    goes on from there (#3501, part of #1728). One page is always read."""
    out = []
    if budget is None:
        budget = pass_budget()
    start = time.monotonic()
    while True:
        st, body = get("/events?after=%d&limit=%d" % (after, limit))
        if st != 200:
            raise OSError("hub said %s for /events" % st)
        page = body["events"]
        out += [r for r in page if r.get("type") in HUB_TYPES]
        if page:
            after = page[-1]["id"]
        if len(page) < limit:
            return out, after
        if time.monotonic() - start >= budget:
            print("events export: EXPORT_PASS_MAX_S budget of %gs spent; stopped at hub event id %d,"
                  " the rest is read next run" % (budget, after), file=sys.stderr)
            return out, after


def cursor_path(out):
    return out + ".cursor"


def read_cursor(out):
    """(last hub event id read, open leases map); (0, {}) if missing or bad."""
    try:
        with open(cursor_path(out), encoding="utf-8") as f:
            c = json.load(f)
        return int(c["after"]), {str(k): str(v) for k, v in dict(c["leases"]).items()}
    except (OSError, ValueError, KeyError, TypeError):
        return 0, {}


def write_cursor(out, after, leases):
    """Atomic: temp file, then os.replace."""
    p = cursor_path(out)
    with open(p + ".tmp", "w", encoding="utf-8") as f:
        json.dump({"after": after, "leases": leases}, f, sort_keys=True)
    os.replace(p + ".tmp", p)


def export_from_hub(out, get, entries, log_lines, db_path=None, move_lines=(), hub_cases=()):
    """Export with hub events read from the cursor on (#3312, part of
    #1728). A hub last_id below the cursor (a reset store) starts at 0.
    The cursor is written only after the out file, so a failed run reads
    the same events again."""
    after, leases = read_cursor(out)
    st, body = get("/events?limit=0")
    if st != 200:
        raise OSError("hub said %s for /events" % st)
    if int(body.get("last_id") or 0) < after:
        after, leases = 0, {}
    rows, last = fetch_hub_events(get, after)
    n = export(out, entries, log_lines, db_path, move_lines, rows, hub_cases, leases)
    write_cursor(out, last, leases)
    return n
