#!/usr/bin/env python3
"""ingest (#1769, plan wiki/plans/rebuild-phase-4.md step 10): shadow copy of the
secretary queue into hub objects. One pass, then exit.

  ingest.py --socket HUB_SOCKET --queue-copy DB_COPY [--refusals FILE.jsonl]

For each waiting user comment or issue in the COPY of the secretary queue: one message to
`secretary` and one reply task (payload: role, start_by = now+10 min, due_by = now+30 min).
For each reply in the copy's outbox (last 24 h): one deadline per "Deadline: X by HH:MM" line.
For each line of the refusals file ({"text","reasons"}): one pain call (claim-gate refusal).

Safety: the copy is opened read-only and the live queue is refused by path; this code never
calls gh or any GitHub API, so nothing is written to GitHub.
Wrap (#3014): the item title and body and the refused text go through agent_firewall.wrap
once, before the hub write (truncated first, so the closing tag is never cut). Keys unchanged.
Dedupe: every hub write carries Idempotency-Key "ingest:SOURCE:STEP"; the hub replays the
first answer, so a second pass (or a pass after a crash between the two writes) adds nothing.
Python 3 stdlib only. Exit 0 ok, 1 when some write failed, 2 on bad arguments.
"""
import argparse
import hashlib
import http.client
import json
import os
import socket
import sqlite3
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mlog  # noqa: E402
import promises  # noqa: E402
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "hub"))
import client_env  # noqa: E402  the account token, read per call (#2686)
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "agent-firewall"))
import agent_firewall  # noqa: E402  wraps outside text once (#3014)

KINDS = ("comment", "issue")
START_AFTER, DUE_AFTER = 600, 1800  # +10 min, +30 min
BODY_MAX = 4000
RECENT = 86400
DEFAULT_LIVE_DB = os.path.expanduser("~/.local/state/claude-setup/secretary.db")


class HubError(Exception):
    pass


class Hub:
    def __init__(self, sock, token=None):
        self.sock = sock
        self.token = token

    def call(self, method, path, body=None, key=None):
        class C(http.client.HTTPConnection):
            def connect(c):
                c.sock = socket.socket(socket.AF_UNIX)
                c.sock.settimeout(10)
                c.sock.connect(self.sock)
        c = C("localhost")
        try:
            h = {"X-Agent-Token": self.token or client_env.token(), "Content-Type": "application/json"}
            if key:
                h["Idempotency-Key"] = key
            c.request(method, path, body=None if body is None else json.dumps(body), headers=h)
            r = c.getresponse()
            raw = r.read()
        except (OSError, client_env.ClientEnvError) as e:
            raise HubError("%s %s: %s" % (method, path, e))
        finally:
            c.close()
        try:
            out = json.loads(raw) if raw else None
        except ValueError:
            out = None
        if r.status >= 300 or not isinstance(out, dict):
            raise HubError("%s %s: HTTP %s %s" % (method, path, r.status, raw[:200]))
        return out


def open_copy(path):
    """Open the queue copy read-only; refuse the live queue."""
    if not os.path.isfile(path):
        raise SystemExit("ingest: queue copy not found: %s" % path)
    live = os.environ.get("SECRETARY_DB") or DEFAULT_LIVE_DB
    if os.path.exists(live) and os.path.samefile(path, live):
        raise SystemExit("ingest: refused: %s is the live secretary queue; pass a copy" % path)
    return sqlite3.connect("file:%s?mode=ro" % path, uri=True)


def ingest_items(hub, db, now, stats):
    rows = db.execute("SELECT gh_key, kind, issue, repo, title, body FROM items"
                      " WHERE status='waiting' AND kind IN (%s) ORDER BY id"
                      % ",".join("?" * len(KINDS)), KINDS).fetchall()
    for gh_key, kind, issue, repo, title, body in rows:
        ref = "%s#%s" % (repo or "?", issue)
        src = "ingest:" + gh_key
        try:
            msg = hub.call("POST", "/messages", {
                "to": "secretary", "type": "user." + kind,
                "body": "%s (%s):\n%s" % (ref, kind, agent_firewall.wrap(
                    "%s\n\n%s" % (title or "", (body or "")[:BODY_MAX]), ref))},
                key=src + ":message")
            hub.call("POST", "/tasks", {
                "title": "Reply to %s" % ref,
                "payload": {"role": "secretary", "source": gh_key, "repo": repo or "",
                            "issue": issue, "message_id": msg["id"],
                            "start_by": now + START_AFTER, "due_by": now + DUE_AFTER}},
                key=src + ":task")
            stats["items"] += 1
        except HubError as e:
            stats["errors"].append(str(e))


def ingest_promises(hub, db, now, stats):
    if not db.execute("SELECT 1 FROM sqlite_master WHERE name='outbox'").fetchone():
        return
    for oid, body, created in db.execute("SELECT id, body, created FROM outbox ORDER BY id"):
        if not created or not _recent(created, now):
            continue
        for p in promises.parse(body, now):
            try:
                hub.call("POST", "/deadlines", {"due_at": p["due_at"], "note": p["note"]},
                         key="ingest:outbox:%s:deadline:%s" % (oid, p["digest"]))
                stats["deadlines"] += 1
            except HubError as e:
                stats["errors"].append(str(e))


def _recent(created, now):
    import calendar
    import time
    try:
        t = calendar.timegm(time.strptime(created, "%Y-%m-%dT%H:%M:%SZ"))
    except ValueError:
        return True  # unreadable stamp: do not lose a promise
    return t >= now - RECENT


def ingest_refusals(hub, path, stats):
    try:
        lines = open(path).read().splitlines()
    except OSError as e:
        stats["errors"].append("refusals file: %s" % e)
        return
    for line in lines:
        if not line.strip():
            continue
        try:
            r = json.loads(line)
            text = str(r["text"])
        except (ValueError, KeyError, TypeError):
            stats["errors"].append("refusals file: bad line")
            continue
        reasons = "; ".join(str(x) for x in r.get("reasons", []))
        digest = hashlib.sha256(text.encode()).hexdigest()[:16]
        try:
            hub.call("POST", "/pain", {
                "kind": "claim_gate.refused",
                "text": "refused: %s\n--- refused text ---\n%s" % (reasons[:500], agent_firewall.wrap(
                    text[:BODY_MAX], "refusal:" + digest))},
                key="ingest:refusal:" + digest)
            stats["pain"] += 1
        except HubError as e:
            stats["errors"].append(str(e))


def run(sock, queue_copy, refusals=None):
    """One pass. Returns {"items", "deadlines", "pain", "errors"}: objects handled this pass (a replayed write counts too; the hub holds one)."""
    db = open_copy(queue_copy)
    stats = {"items": 0, "deadlines": 0, "pain": 0, "errors": []}
    try:
        hub = Hub(sock)
        now = hub.call("GET", "/time")["now"]
        ingest_items(hub, db, now, stats)
        ingest_promises(hub, db, now, stats)
    finally:
        db.close()
    if refusals:
        ingest_refusals(hub, refusals, stats)
    _log_run(stats)
    return stats


def _log_run(stats):
    """Master log (#2979): done = level 1 when something was handled, level 0 (dropped) when quiet; failed = level 2."""
    n = stats["items"] + stats["deadlines"] + stats["pain"]
    mlog.log("done", 1 if n else 0, "run", "items=%d deadlines=%d pain=%d errors=%d" % (
        stats["items"], stats["deadlines"], stats["pain"], len(stats["errors"])))
    if stats["errors"]:
        mlog.log("failed", 2, "run", "%d errors, first: %s" % (len(stats["errors"]), stats["errors"][0]))


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--socket", required=True)
    ap.add_argument("--queue-copy", required=True)
    ap.add_argument("--refusals")
    a = ap.parse_args(argv)
    try:
        stats = run(a.socket, a.queue_copy, a.refusals)
    except HubError as e:
        print("ingest: hub: %s" % e, file=sys.stderr)
        mlog.log("failed", 2, "run", "hub: %s" % e)
        return 1
    for e in stats["errors"]:
        print("ingest: " + e, file=sys.stderr)
    print(json.dumps({k: (len(v) if k == "errors" else v) for k, v in stats.items()}))
    return 1 if stats["errors"] else 0


if __name__ == "__main__":
    sys.exit(main())
