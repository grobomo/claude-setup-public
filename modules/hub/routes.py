"""Hub routes (#1766): one method per contract route, on top of store.py.

Name rule (same as the stub): r_METHOD_path, e.g. POST /tasks/{id}/claim ->
r_post_tasks_id_claim. Each gets (agent, path_args, query, body) and returns
(status, body). Every write goes through self.write(), so it is one transaction
with exactly one event (rule 1) and, when the call carries an Idempotency-Key,
the saved answer (rule 2). Claims check the task state inside that transaction,
under the single writer lock, so two claims give one lease and one 409 (rule 3).
"""
import json

DEFAULT_TTL = 900
WORKER_SLOTS = 3  # GET /status: fixed until slots are configured (#1820)
DAY = 86400
EVENTS_LIMIT = 100  # GET /events default page size (#2352)
EVENTS_MAX = 1000  # largest page a caller may ask for
TABLES = ["event", "lease", "task",  # lease first: it references task
          "deadline", '"case"', "message", "verdict",
          "journal", "idempotency", "counter"]


class HubError(Exception):
    def __init__(self, code, field=None, epoch=None):
        self.code, self.field, self.epoch = code, field, epoch


def clean(row, rename=None, drop=(), json_cols=()):
    """Row dict -> contract shape: no NULLs, JSON columns parsed, columns renamed."""
    out = {}
    for k, v in row.items():
        if v is None or k in drop:
            continue
        out[(rename or {}).get(k, k)] = json.loads(v) if k in json_cols else v
    return out


def task_out(r):
    return clean(r, json_cols=("payload",))


def case_out(r):
    return clean(r, drop=("resolution",), json_cols=("subjects",))


def msg_out(r):
    return clean(r, rename={"from_agent": "from", "to_agent": "to"})


def unread_only(q):
    """GET /messages?unread=1 (#2725). Only "1" is a value; anything else is a 400, not a silent full list."""
    if "unread" in q and q["unread"] != "1":
        raise HubError("wrong_type", "unread")
    return "unread" in q


def journal_out(r):
    return clean(r, json_cols=("body",))


class Routes:
    def __init__(self, store, cond, contract):
        self.s, self.cond, self.c = store, cond, contract
        self.idem_key = None  # set by the hub while it holds the writer lock

    # --- plumbing ---
    def write(self, etype, agent, fn, fence_route=False):
        """fn(conn) -> ((status, body), event_data). Saves the idempotency answer in the same transaction."""
        key = self.idem_key

        def tx(c):
            answer, data = fn(c)
            if key:
                c.execute("INSERT INTO idempotency(agent, key, status, response) VALUES (?,?,?,?)",
                          (agent, key, answer[0], json.dumps(answer[1])))
            return answer, data
        with self.cond:
            answer, _ = self.s.write(etype, agent, tx, fence_route)
            self.cond.notify_all()
        return answer

    def saved_answer(self, agent, key):
        r = self.s.w.execute("SELECT status, response FROM idempotency WHERE agent=? AND key=?",
                             (agent, key)).fetchone()
        return (r[0], json.loads(r[1])) if r else None

    def one(self, c, sql, args):
        r = c.execute(sql, args).fetchone()
        if r is None:
            raise HubError("not_found")
        return dict(r)

    def expire(self):
        """Rule 4: release every lease past expires_at, one event each. Returns the count."""
        n = 0
        with self.cond:
            if self.s.fence()[1] != "primary":
                return 0  # a fenced hub writes nothing, not even expiry; reads still work (#2134)
            now = self.s.clock.now()
            ids = [r[0] for r in self.s.w.execute(
                "SELECT id FROM lease WHERE expires_at <= ? ORDER BY id", (now,))]
            for lid in ids:
                def fn(c, lid=lid):
                    tid = c.execute("SELECT task_id FROM lease WHERE id=?", (lid,)).fetchone()[0]
                    c.execute("DELETE FROM lease WHERE id=?", (lid,))
                    c.execute("UPDATE task SET state='ready', lease_id=NULL WHERE id=?", (tid,))
                    return None, {"lease_id": lid, "task_id": tid}
                self.s.write("lease.expired", "hub", fn)
                n += 1
            if n:
                self.cond.notify_all()
        return n

    def reset(self):
        """Test mode only: empty every table, event ids start at 1 again. Not a write: no event."""
        with self.cond:
            c = self.s.w
            c.execute("BEGIN IMMEDIATE")
            try:
                for t in TABLES:
                    c.execute("DELETE FROM %s" % t)
                c.execute("DELETE FROM sqlite_sequence")
                c.execute("UPDATE fence SET epoch=0, role='primary', since='' WHERE id=1")
                c.execute("COMMIT")
            except BaseException:
                c.execute("ROLLBACK")
                raise

    def intq(self, q, k):
        try:
            return int(q[k]) if k in q else None
        except ValueError:
            raise HubError("wrong_type", k)

    # --- tasks and leases ---
    def r_post_tasks(self, agent, a, q, b):
        def fn(c):
            tid = self.s.next_id(c, "t")
            p = json.dumps(b["payload"]) if "payload" in b else None
            c.execute("INSERT INTO task(id, title, state, created_at, payload, hold) VALUES (?,?,?,?,?,?)",
                      (tid, b["title"], "ready", self.s.clock.now(), p, b.get("hold")))
            return (201, task_out(self.one(c, "SELECT * FROM task WHERE id=?", (tid,)))), {"task_id": tid}
        return self.write("task.created", agent, fn)

    def r_get_tasks_id(self, agent, a, q, b):
        rows = self.s.read("SELECT * FROM task WHERE id=?", (a["id"],))
        if not rows:
            raise HubError("not_found")
        return 200, task_out(rows[0])

    def r_get_tasks(self, agent, a, q, b):
        if "state" in q:
            rows = self.s.read("SELECT * FROM task WHERE state=? ORDER BY rowid", (q["state"],))
        else:
            rows = self.s.read("SELECT * FROM task ORDER BY rowid")
        return 200, {"tasks": [task_out(r) for r in rows]}

    def r_post_tasks_id_hold(self, agent, a, q, b):  # v5 (#1943): {hold} sets, {} clears (NULL)
        def fn(c):
            self.one(c, "SELECT id FROM task WHERE id=?", (a["id"],))
            c.execute("UPDATE task SET hold=? WHERE id=?", (b.get("hold"), a["id"]))
            t = task_out(self.one(c, "SELECT * FROM task WHERE id=?", (a["id"],)))
            return (200, t), {"task_id": t["id"], "hold": b.get("hold", "")}
        return self.write("task.hold", agent, fn)

    def r_post_tasks_id_claim(self, agent, a, q, b):
        def fn(c):
            t = self.one(c, "SELECT * FROM task WHERE id=?", (a["id"],))
            if t["state"] != "ready" or t.get("hold"):  # held: 409 too (#2267)
                raise HubError("conflict")
            lid = self.s.next_id(c, "l")
            ls = {"id": lid, "task_id": t["id"], "agent": agent, "expires_at": self.s.clock.now() + b["ttl"]}
            c.execute("INSERT INTO lease(id, task_id, agent, expires_at) VALUES (?,?,?,?)",
                      (lid, t["id"], agent, ls["expires_at"]))
            c.execute("UPDATE task SET state='claimed', lease_id=? WHERE id=?", (lid, t["id"]))
            return (201, ls), {"task_id": t["id"], "lease_id": lid}
        return self.write("task.claimed", agent, fn)

    def lease_of(self, c, agent, lid):
        ls = self.one(c, "SELECT * FROM lease WHERE id=?", (lid,))  # expired: already gone, 404
        if ls["agent"] != agent:
            raise HubError("forbidden")
        return ls

    def r_post_leases_id_heartbeat(self, agent, a, q, b):
        def fn(c):
            ls = self.lease_of(c, agent, a["id"])
            ls["expires_at"] = self.s.clock.now() + b.get("ttl", DEFAULT_TTL)
            c.execute("UPDATE lease SET expires_at=? WHERE id=?", (ls["expires_at"], ls["id"]))
            return (200, ls), {"lease_id": ls["id"]}
        return self.write("lease.heartbeat", agent, fn)

    def finish(self, agent, lid, state, etype, data):
        def fn(c):
            ls = self.lease_of(c, agent, lid)
            c.execute("DELETE FROM lease WHERE id=?", (lid,))
            c.execute("UPDATE task SET state=?, lease_id=NULL WHERE id=?", (state, ls["task_id"]))
            t = task_out(self.one(c, "SELECT * FROM task WHERE id=?", (ls["task_id"],)))
            return (200, t), dict(data, task_id=t["id"], lease_id=lid)
        return self.write(etype, agent, fn)

    def r_post_leases_id_complete(self, agent, a, q, b):
        return self.finish(agent, a["id"], "done", "task.completed", {"result": b.get("result", {})})

    def r_post_leases_id_release(self, agent, a, q, b):
        return self.finish(agent, a["id"], "ready", "lease.released", {})

    # --- deadlines ---
    def r_post_deadlines(self, agent, a, q, b):
        def fn(c):
            did = self.s.next_id(c, "d")
            c.execute("INSERT INTO deadline(id, due_at, state, task_id, note) VALUES (?,?,?,?,?)",
                      (did, b["due_at"], "pending", b.get("task_id"), b.get("note")))
            return (201, clean(self.one(c, "SELECT * FROM deadline WHERE id=?", (did,)))), {"deadline_id": did}
        return self.write("deadline.created", agent, fn)

    def r_get_deadlines(self, agent, a, q, b):
        lim = self.intq(q, "due_before")
        if lim is None:
            rows = self.s.read("SELECT * FROM deadline ORDER BY rowid")
        else:
            rows = self.s.read("SELECT * FROM deadline WHERE due_at < ? ORDER BY rowid", (lim,))
        return 200, {"deadlines": [clean(r) for r in rows]}

    def r_post_deadlines_id_fire(self, agent, a, q, b):
        def fn(c):
            d = self.one(c, "SELECT * FROM deadline WHERE id=?", (a["id"],))
            if d["state"] == "fired":
                raise HubError("conflict")
            c.execute("UPDATE deadline SET state='fired' WHERE id=?", (d["id"],))
            d["state"] = "fired"
            return (200, clean(d)), {"deadline_id": d["id"]}
        return self.write("deadline.fired", agent, fn)

    # --- pain and cases ---
    def r_post_pain(self, agent, a, q, b):
        # v2 (#1763): one non-closed case per fingerprint; a repeat merges.
        # Runs under the writer lock, so concurrent repeats see each other.
        fp, subj = b.get("fingerprint"), b.get("subject")
        ev = {"evidence": b["evidence"]} if "evidence" in b else {}

        def fn(c):
            now = self.s.clock.now()
            old = fp and c.execute('SELECT * FROM "case" WHERE fingerprint=? AND state!=\'closed\'',
                                   (fp,)).fetchone()
            if old:
                cs = dict(old)
                subs = json.loads(cs["subjects"])
                if subj and subj not in subs:
                    subs.append(subj)
                c.execute('UPDATE "case" SET signal_count=signal_count+1, last_ts=?, subjects=?,'
                          ' text=? WHERE id=?',  # #2948: newest text wins
                          (now, json.dumps(subs), b["text"], cs["id"]))
                cid, etype = cs["id"], "case.merged"
            else:
                cid, etype = self.s.next_id(c, "c"), "case.opened"
                c.execute('INSERT INTO "case"(id, kind, state, opened_at, text, task_id, fingerprint, source,'
                          ' severity, subjects, first_ts, last_ts) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)',
                          (cid, b["kind"], "open", now, b["text"], b.get("task_id"), fp, b.get("source"),
                           b.get("severity"), json.dumps([subj] if subj else []), now, now))
            out = case_out(self.one(c, 'SELECT * FROM "case" WHERE id=?', (cid,)))
            return (201, out), dict(ev, case_id=cid, _etype=etype)
        return self.write("case.opened", agent, fn)

    def r_get_cases(self, agent, a, q, b):
        return 200, {"cases": [case_out(r) for r in self.s.read('SELECT * FROM "case" ORDER BY rowid')]}

    def r_post_cases_id_close(self, agent, a, q, b):
        res = b.get("resolution", "")

        def fn(c):
            cs = self.one(c, 'SELECT * FROM "case" WHERE id=?', (a["id"],))
            if cs["state"] == "closed":
                raise HubError("conflict")
            c.execute('UPDATE "case" SET state=\'closed\', resolution=? WHERE id=?', (res, cs["id"]))
            cs["state"] = "closed"
            return (200, case_out(cs)), {"case_id": cs["id"], "resolution": res}
        return self.write("case.closed", agent, fn)

    def r_post_cases_id_state(self, agent, a, q, b):
        # v3 (#1779): compare-and-set; 409 when the case is not in state `expect` (closing is /close)
        cols = ("state", "owner", "runbook", "deadline", "attempts")
        upd = {k: b[k] for k in cols if k in b}

        def fn(c):
            cs = self.one(c, 'SELECT * FROM "case" WHERE id=?', (a["id"],))
            if cs["state"] != b["expect"]:
                raise HubError("conflict")
            sets = ", ".join("%s=?" % k for k in upd)
            c.execute('UPDATE "case" SET %s WHERE id=?' % sets, tuple(upd.values()) + (cs["id"],))
            cs.update(upd)
            return (200, case_out(cs)), {"case_id": cs["id"], "state": cs["state"], "from": b["expect"]}
        return self.write("case.state", agent, fn)

    # --- messages, verdicts, journal ---
    def r_post_messages(self, agent, a, q, b):
        def fn(c):
            mid = self.s.next_id(c, "m")
            c.execute("INSERT INTO message(id, from_agent, to_agent, type, body, at) VALUES (?,?,?,?,?,?)",
                      (mid, agent, b["to"], b["type"], b["body"], self.s.clock.now()))
            return (201, msg_out(self.one(c, "SELECT * FROM message WHERE id=?", (mid,)))), {"message_id": mid}
        return self.write("message.sent", agent, fn)

    def r_get_messages(self, agent, a, q, b):  # v7 (#2725): ?unread=1 leaves out read ones
        sql = "SELECT * FROM message WHERE to_agent=?"
        if unread_only(q):
            sql += " AND read_at IS NULL"
        rows = self.s.read(sql + " ORDER BY rowid", (q["to"],))
        return 200, {"messages": [msg_out(r) for r in rows]}

    def r_post_messages_id_read(self, agent, a, q, b):  # v7 (#2725): idempotent, first read_at kept
        def fn(c):
            self.one(c, "SELECT id FROM message WHERE id=?", (a["id"],))  # unknown id: 404
            c.execute("UPDATE message SET read_at = COALESCE(read_at, ?) WHERE id=?", (self.s.clock.now(), a["id"]))
            return (200, msg_out(self.one(c, "SELECT * FROM message WHERE id=?", (a["id"],)))), {"message_id": a["id"]}
        return self.write("message.read", agent, fn)

    def r_post_verdicts(self, agent, a, q, b):
        def fn(c):
            vid = self.s.next_id(c, "v")
            c.execute("INSERT INTO verdict(id, sha, verdict, agent, at, reason) VALUES (?,?,?,?,?,?)",
                      (vid, b["sha"], b["verdict"], agent, self.s.clock.now(), b.get("reason")))
            return (201, clean(self.one(c, "SELECT * FROM verdict WHERE id=?", (vid,)))), {"verdict_id": vid}
        return self.write("verdict.recorded", agent, fn)

    def r_get_verdicts(self, agent, a, q, b):
        rows = self.s.read("SELECT * FROM verdict WHERE sha=? ORDER BY rowid", (q["sha"],))
        return 200, {"verdicts": [clean(r) for r in rows]}

    def r_post_journal(self, agent, a, q, b):
        def fn(c):
            jid = self.s.next_id(c, "j")
            body = json.dumps(b["body"]) if "body" in b else None
            c.execute("INSERT INTO journal(id, task, type, agent, at, body) VALUES (?,?,?,?,?,?)",
                      (jid, b["task"], b["type"], agent, self.s.clock.now(), body))
            return (201, journal_out(self.one(c, "SELECT * FROM journal WHERE id=?", (jid,)))), {"entry_id": jid}
        return self.write("journal.added", agent, fn)

    def r_get_journal(self, agent, a, q, b):
        rows = self.s.read("SELECT * FROM journal WHERE task=? ORDER BY rowid", (q["task"],))
        return 200, {"entries": [journal_out(r) for r in rows]}

    # --- events, health, time, sweeps ---
    def r_get_events(self, agent, a, q, b):
        """Long-poll: wait up to `wait` real seconds (I/O, not hub time) for an event after `after`.
        At most `limit` events (default EVENTS_LIMIT, cap EVENTS_MAX); `last_id` is the newest
        event id, so limit=0 lets a new follower start at the newest without old events (#2352)."""
        import time
        after, wait = self.intq(q, "after") or 0, self.intq(q, "wait") or 0
        limit = self.intq(q, "limit")
        limit = EVENTS_LIMIT if limit is None else max(0, min(limit, EVENTS_MAX))
        if limit == 0:
            return 200, {"events": [], "last_id": self.s.last_event_id()}
        end = time.monotonic() + min(wait, 60)
        with self.cond:
            while True:
                self.expire()
                evs = self.s.events_after(after, limit)
                left = end - time.monotonic()
                if evs or left <= 0:
                    return 200, {"events": evs, "last_id": self.s.last_event_id()}
                self.cond.wait(left)

    def r_get_health(self, agent, a, q, b):
        epoch, role, _ = self.s.fence()
        return 200, {"ok": True, "contract_version": self.c["version"], "epoch": epoch, "role": role}

    # --- fence (v6, #2134; wiki/plans/rebuild-phase-8.md section 2) ---
    def fence_out(self, row=None):
        epoch, role, since = row or self.s.fence()
        return {"epoch": epoch, "role": role, "since": int(since or 0), "lease_ok": True}  # self-fence off

    def set_fence(self, etype, agent, data, new):
        """new(epoch, role) -> (epoch, role), or raises. One write, one event (rule 1)."""
        def fn(c):
            epoch, role = c.execute("SELECT epoch, role FROM fence WHERE id=1").fetchone()
            e2, r2 = new(epoch, role)
            now = str(self.s.clock.now())
            c.execute("UPDATE fence SET epoch=?, role=?, since=? WHERE id=1", (e2, r2, now))
            return (200, self.fence_out((e2, r2, now))), dict(data, epoch=e2, role=r2, was_epoch=epoch, was_role=role)
        return self.write(etype, agent, fn, fence_route=True)

    def r_get_fence(self, agent, a, q, b):
        return 200, self.fence_out()

    def r_post_fence_promote(self, agent, a, q, b):
        def new(epoch, role):  # compare-and-set: two promotes with the same numbers give one winner
            if b["from_epoch"] != epoch or b["to_epoch"] <= epoch:
                raise HubError("stale_epoch", "from_epoch", epoch)
            return b["to_epoch"], "primary"
        return self.set_fence("fence.promoted", agent, {}, new)

    def r_post_fence_demote(self, agent, a, q, b):
        return self.set_fence("fence.demoted", agent, {}, lambda e, r: (e, b["to_role"]))

    def supersede(self, client_epoch):
        """A client saw a newer hub: fence this one (event fence.superseded)."""
        def new(epoch, role):
            return epoch, "fenced"
        self.set_fence("fence.superseded", "hub", {"client_epoch": client_epoch}, new)

    def r_get_time(self, agent, a, q, b):
        return 200, {"now": self.s.clock.now()}

    def r_get_status(self, agent, a, q, b):
        """Read-only summary (#1820). sync_lag stays absent until sync exists."""
        now = self.s.clock.now()
        out = {"now": now, "tasks_ready": 0, "tasks_claimed": 0, "tasks_done": 0}
        for r in self.s.read("SELECT state, COUNT(*) AS n FROM task GROUP BY state"):
            out["tasks_" + r["state"]] = r["n"]
        out["deadlines_due"] = [clean(r) for r in self.s.read(
            "SELECT * FROM deadline WHERE state='pending' AND due_at < ? ORDER BY due_at, rowid", (now + DAY,))]
        out["cases_open"] = [case_out(r) for r in self.s.read(
            'SELECT * FROM "case" WHERE state!=\'closed\' ORDER BY rowid')]
        busy = self.s.read("SELECT COUNT(*) AS n FROM lease")[0]["n"]
        out["slots_busy"], out["slots_free"] = busy, max(0, WORKER_SLOTS - busy)
        last = self.s.read("SELECT MAX(at) AS at FROM event")[0]["at"]
        if last is not None:
            out["last_tick_at"] = last
        return 200, out

    def r_post_expire(self, agent, a, q, b):
        return 200, {"expired": self.last_expired}  # the hub ran the sweep for this call

    def r_post_test_advance(self, agent, a, q, b):
        self.s.clock.advance(b["seconds"])
        return 200, {"now": self.s.clock.now()}

    def r_post_test_reset(self, agent, a, q, b):
        self.reset()
        return 200, {}
