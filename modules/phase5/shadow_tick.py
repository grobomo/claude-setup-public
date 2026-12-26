"""One tick of the replies shadow (#2150, part of #1728).

Plan: wiki/plans/rebuild-phase-5.md, "Shadow" and the replies pair.
tick(...) does nothing unless the switch for "replies" reads `shadow`.
In shadow, for each recent secretary item (read-only DB):
  1. reply_task: one hub task per item (idempotent, key reply-ID).
  2. draft: env PHASE5_DRAFT_CMD (item text on stdin, draft on stdout)
     goes to the ShadowOutbox only. Unset = no draft (a gap the ledger
     then shows as "missing", which is true).
  3. replies_shadow.run compares; a row goes to the hub journal only when
     its key is not in the rows file (<outbox>.ledger-rows.json) yet; the
     others are repeats (#2704). With no rows file every row is posted, so
     removing the rows file posts every row again.
Only items of the kinds the hub gets are looked at (SHADOW_KINDS):
p0 and alert items are skipped, with no reply task, draft or row.
Never writes to GitHub, the board or the secretary DB.
"""
import calendar
import json
import importlib.util
import os
import sqlite3
import subprocess
import sys
import time

_HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(_HERE, "..", "..", "tools"))
from atomic_write import write_atomic  # noqa: E402


def _load(name, f):
    s = importlib.util.spec_from_file_location(name, os.path.join(_HERE, f))
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


live = _load("replies_live", "replies_live.py")
shadow = _load("replies_shadow", "replies_shadow.py")
ledger = shadow.ledger
limiter = _load("runner_limiter", "../runner/limiter.py")
# KINDS in modules/ingest/ingest.py plus the chat hand-off (#2772).
SHADOW_KINDS = ("comment", "issue", "chat")
WINDOW = 24 * 3600  # items older than this are not looked at


def _epoch(iso):
    return calendar.timegm(time.strptime(iso, "%Y-%m-%dT%H:%M:%SZ"))


def read_items(db_path, now):
    """[(item dict, text)] arrived within WINDOW, DB opened read-only."""
    c = sqlite3.connect("file:%s?mode=ro" % db_path, uri=True)
    try:
        out = []
        for i, repo, num, title, body, created in c.execute(
                "SELECT id, repo, issue, title, body, created FROM items"
                " WHERE kind IN (%s)" % ",".join("?" * len(SHADOW_KINDS)),
                SHADOW_KINDS):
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


def read_closed(db_path):
    """{item id: note} of every done or deferred item, any age (#2688)."""
    c = sqlite3.connect("file:%s?mode=ro" % db_path, uri=True)
    try:
        return {r[0]: r[1] or "" for r in c.execute(
            "SELECT id, note FROM items WHERE status IN ('done', 'deferred')")}
    finally:
        c.close()


# Time budget (#2169, #2696): tools/draft-shadow-reply needs at most
# 380 s (two 100 s drafts, two 90 s checks, #2714); 390 s leaves 10 s spare.
# DRAFT_MAX (1; 2 before #2751) x 390 s = 780 s, below the unit's TimeoutStartSec (900 s).
DRAFT_CALL_TIMEOUT_S = 390


CHECK_NOTES = ("check timeout after", "check unchecked", "check crashed",
               "verdict not kept")


def draft_or_reason(text, key=None):
    """(draft, None) or (None, reason). The reason never holds item or
    draft text: the drafter's last stderr line names the cause (#2694)."""
    cmd = os.environ.get("PHASE5_DRAFT_CMD")
    if not cmd:
        return None, "no PHASE5_DRAFT_CMD"
    try:
        r = subprocess.run([cmd], input=text, capture_output=True, text=True,
                           timeout=DRAFT_CALL_TIMEOUT_S)
    except subprocess.TimeoutExpired:
        return None, "timeout after %d s" % DRAFT_CALL_TIMEOUT_S
    except OSError as e:
        return None, "cannot run: %s" % type(e).__name__
    out = r.stdout.strip()
    err = [x.strip() for x in (r.stderr or "").splitlines() if x.strip()]
    if key:
        for x in err:  # wall time of each claude call (#2751)
            if x.startswith("draft time "):
                print("%s %s" % (key, x))
    if r.returncode == 0 and out:
        # The drafter keeps a draft its check did not judge; say so
        # (#2704; unchecked and crashed too, #3131).
        un = [x for x in err if x.startswith(CHECK_NOTES)]
        return out, (un[-1][:200] if un else None)
    return None, (err[-1][:200] if err else "exit %d, no reason" % r.returncode)


def split_kind(d):
    """(kind, text) from a drafter answer. A first line 'ACTION: KIND'
    is the kind (#3005); no such line = (None, d), an old drafter."""
    head, _, rest = d.partition("\n")
    if head.startswith("ACTION:"):
        return head[len("ACTION:"):].strip().lower(), rest.strip()
    return None, d


def make_draft(text, key=None, try_n=None):
    d, why = draft_or_reason(text, key)
    if d is None and key:
        print("draft failed %s try %s: %s" % (key, try_n, why))
    elif why and key:
        print("draft unchecked %s try %s: %s" % (key, try_n, why))
    return d


def _max_drafts():
    try:
        return int(os.environ.get("PHASE5_DRAFT_MAX", "1"))
    except ValueError:
        return 1


def _min_ram_mb():
    try:
        return int(os.environ.get("PHASE5_DRAFT_RAM_MB", "700"))
    except ValueError:
        return 700


def low_ram():
    """Free MB when under the floor, else None (also None if unreadable)."""
    kb = limiter.read_mem_kb()
    if kb is None:
        return None
    mb, floor = kb // 1024, _min_ram_mb()
    return mb if mb < floor else None


MAX_TRIES = 2  # an item whose draft failed is tried at most twice in total


def _tries_path(outbox_dir):
    return outbox_dir.rstrip("/") + ".draft-tries.json"


def _read_tries(path):
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def _rows_path(outbox_dir):
    return outbox_dir.rstrip("/") + ".ledger-rows.json"


def draft_order(items, rowed, closed, have, old=None):
    """Items worth a draft (#2691): first the items the old side acted on
    (old: {id: kind}, kind not None), oldest first, since only they can be
    compared and the oldest is nearest its missing row; then the rest,
    oldest first (#3057). Skipped: already drafted
    (key in have), already has a ledger row (id in rowed: the journal key
    shadow-row-ID is taken, so a later row is a dropped repeat) or merged
    into another item (the ledger gives it no row)."""
    out = [(it, tx) for it, tx in items
           if "item-%s" % it["id"] not in have and str(it["id"]) not in rowed
           and not closed.get(it["id"], "").startswith("merged into")]
    old = old or {}
    return sorted(out, key=lambda p: (old.get(p[0]["id"]) is None,
                                      p[0]["arrived"], p[0]["id"]))


MAX_OLD_ENDS = 50  # per tick: a backlog must not stretch the tick (#2721)


def end_old_reply_deadlines(hub, closed, now):
    """End pending 'reply to item N' deadlines whose item N is done or
    deferred, whatever its age (#2721). The handled loop only sees items
    under WINDOW, so deadlines made before #2683 shipped stayed pending.
    An open or unknown item keeps its deadline. Returns how many ended."""
    st, body = hub.get("/deadlines")
    if st != 200:
        raise RuntimeError("hub refused the deadline list: %s" % st)
    n = 0
    for d in (body or {}).get("deadlines", []):
        if n >= MAX_OLD_ENDS:
            break
        note = d.get("note") or ""
        if d.get("state") != "pending" or not note.startswith("reply to item "):
            continue
        try:
            item = int(note[len("reply to item "):])
        except ValueError:
            continue
        if item in closed:
            live.end_reply_deadline(hub, item, now)
            n += 1
    return n


MAX_OLD_HOLDS = 100  # per tick: holds per tick are capped (#3283)


def hold_done_reply_tasks(hub, closed):
    """Hold ready reply tasks (role secretary) whose item is done or
    deferred, so the dispatcher skips them after the replies cutover
    (#3283, part of #1728). Open items, tasks with no item, other roles
    and tasks that already have a hold stay as they are. Returns how
    many were held."""
    st, body = hub.get("/tasks?state=ready")
    if st != 200:
        raise RuntimeError("hub refused the task list: %s" % st)
    n = 0
    for t in (body or {}).get("tasks", []):
        if n >= MAX_OLD_HOLDS:
            break
        p = t.get("payload") or {}
        if p.get("role") != "secretary" or t.get("hold"):
            continue
        try:
            item = int(p.get("item"))
        except (TypeError, ValueError):
            continue
        if item in closed:
            hub.post("/tasks/%s/hold" % t["id"],
                     {"hold": "item done or deferred (shadow tick)"})
            n += 1
    return n


class Rows(list):
    """The new ledger rows; .repeats counts rows already posted (#2704)."""
    repeats = 0


def tick(hub, db_path, outbox_dir, now, state=None):
    """Returns the new ledger rows ([] when the switch is not shadow);
    the result's .repeats counts rows skipped as already posted."""
    if live.cutover.get(live.PAIR, state) != "shadow":
        return Rows()
    box = ledger.ShadowOutbox(outbox_dir)
    items = read_items(db_path, now)
    tp = _tries_path(outbox_dir)
    tries, budget = _read_tries(tp), _max_drafts()
    tasks = {}  # item id -> hub reply task id
    for item, _ in items:
        t = live.reply_task(hub, {"id": item["id"], "repo": item["repo"], "number": item["number"]}, now)
        tasks[item["id"]] = t["id"]
    old = shadow.read_old(db_path)
    closed = read_closed(db_path)
    have = {x["task"] for x in box.drafts()}
    rp = _rows_path(outbox_dir)
    rowed = set(_read_tries(rp) or [])
    for item, text in draft_order(items, rowed, closed, have, old):
        key = "item-%s" % item["id"]
        if not shadow.sampled(item["id"]):
            continue  # outside the fixed sample: no draft, no row (#3070)
        if budget <= 0:
            break
        if tries.get(key, 0) >= MAX_TRIES:
            continue
        free = low_ram()
        if free is not None:
            # No try is counted. The item stays undrafted, so the ledger
            # gets its "missing" row: the skip does not read clean (#2177).
            print("draft skipped: free RAM %d MB under %d MB" % (free, _min_ram_mb()))
            break  # stop drafting for this tick
        budget -= 1  # cost rule: every attempt counts, failed or not
        # Count the try BEFORE the paid call: if systemd kills the tick
        # mid-call, the next tick must still see it (#2169).
        tries[key] = tries.get(key, 0) + 1
        os.makedirs(os.path.dirname(tp) or ".", exist_ok=True)
        write_atomic(tp, json.dumps(tries))
        d = make_draft(text, key, tries[key])
        if d:
            kind, d = split_kind(d)
            box.send(key, "draft", d, kind=kind)
    drafted = {x["task"] for x in box.drafts()}
    # A merged item is closed as part of another item: the ledger gives it
    # no row (replies_shadow.old_kind), but its own deadline is over (#2688).
    handled = [i for i in tasks if old.get(i) is not None or "item-%s" % i in drafted
               or closed.get(i, "").startswith("merged into")]
    for i in handled:
        live.end_reply_deadline(hub, i, now)
    end_old_reply_deadlines(hub, closed, now)
    hold_done_reply_tasks(hub, closed)
    live.close_late_cases(hub, [tasks[i] for i in handled], done_items=closed)
    # Card MI (#1728): a merged item gets no ledger row, even if it was
    # drafted before the merge (that row would count as 'extra').
    ledger_ids = [i for i, _ in items
                  if not closed.get(i["id"], "").startswith("merged into")]
    rows = shadow.run(ledger_ids, old, box.drafts(), now)
    new = Rows()
    for r in rows:
        if r["key"] in rowed:
            new.repeats += 1
            continue
        st, _ = hub.post("/journal", ledger.to_journal(r), key="shadow-row-" + r["key"])
        if st not in (200, 201):
            raise RuntimeError("hub refused the ledger row: %s" % st)
        new.append(r)
        rowed.add(r["key"])
    if new:
        os.makedirs(os.path.dirname(rp) or ".", exist_ok=True)
        write_atomic(rp, json.dumps(sorted(rowed)))
    return new
