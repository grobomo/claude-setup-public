#!/usr/bin/env python3
"""hub-stub (#1757): in-memory hub for Phases 2-4 to code against.

Same contract file as the real hub (modules/hub/contract/hub-api.json), same routes,
no durability. usage: hub-stub.py --socket PATH [--test-mode]
Test routes (/_test/advance, /_test/reset) exist only with --test-mode or when
HUB_CLOCK_FILE is set (the harness fake clock, one integer of epoch seconds).
Stdlib only.
"""
import argparse, http.server, json, os, re, socketserver, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
CONTRACT = os.path.join(HERE, "..", "contract", "hub-api.json")
DEFAULT_TTL = 900
EVENTS_LIMIT = 100  # GET /events default page size (#2352)
EVENTS_MAX = 1000  # largest page a caller may ask for
WORKER_SLOTS, DAY = 3, 86400  # GET /status (#1820)
PY = {"string": str, "integer": int, "boolean": bool, "object": dict, "array": list}


class Clock:
    """Rule 5: the only place that reads time. File clock (harness) or real + offset."""

    def __init__(self, path=None):
        self.path, self.offset = path, 0

    def now(self):
        if self.path:
            with open(self.path) as f:
                return int(f.read().strip())
        return int(time.time()) + self.offset

    def advance(self, seconds):
        if self.path:
            tmp = self.path + ".tmp"
            with open(tmp, "w") as f:
                f.write("%d\n" % (self.now() + seconds))
            os.replace(tmp, self.path)
        else:
            self.offset += seconds


def handler_name(r):
    return "r_" + r["method"].lower() + "_" + re.sub(r"\W+", "_", r["path"]).strip("_")


class HubError(Exception):
    def __init__(self, code, field=None, epoch=None):
        self.code, self.field, self.epoch = code, field, epoch


def check(schema, value, types):
    """Validate value against a contract type. Raises HubError (400 family)."""
    if not isinstance(value, dict):
        raise HubError("wrong_type")
    props = schema["properties"]
    for k in value:
        if k not in props:
            raise HubError("unknown_field", k)
    for k in schema["required"]:
        if k not in value:
            raise HubError("missing_field", k)
    for k, v in value.items():
        p = props[k]
        ok = isinstance(v, PY[p["type"]]) and not (p["type"] == "integer" and isinstance(v, bool))
        if not ok or ("enum" in p and v not in p["enum"]):
            raise HubError("wrong_type", k)


class Hub:
    def __init__(self, contract, clock, test_mode):
        self.c, self.clock, self.test_mode = contract, clock, test_mode
        self.types = contract["types"]
        self.routes = []
        for r in contract["routes"]:
            rx = re.compile("^" + re.sub(r"\{(\w+)\}", r"(?P<\1>[^/]+)", r["path"]) + "$")
            self.routes.append((r, rx))
            if not hasattr(self, handler_name(r)):
                raise SystemExit("hub-stub: no handler for %s %s" % (r["method"], r["path"]))
        self.lock = threading.Condition()
        self.reset()

    def reset(self):
        self.n = 0
        self.tasks, self.leases, self.deadlines, self.cases = {}, {}, {}, {}
        self.messages, self.verdicts, self.journal, self.events, self.idem = [], [], [], [], {}
        self.fence = {"epoch": 0, "role": "primary", "since": 0, "lease_ok": True}  # v6 (#2134)

    def nid(self, p):
        self.n += 1
        return "%s-%d" % (p, self.n)

    def event(self, typ, agent, data):  # rule 1: every write appends exactly one event
        self.events.append({"id": len(self.events) + 1, "type": typ, "at": self.clock.now(),
                            "agent": agent, "data": data, "epoch": self.fence["epoch"]})
        self.lock.notify_all()

    def expire(self):  # rule 4: lazy expiry on every call
        now, n = self.clock.now(), 0
        if self.fence["role"] != "primary":
            return 0  # a fenced hub writes nothing (#2134)
        for lid, ls in sorted(self.leases.items()):
            if ls["expires_at"] <= now:
                del self.leases[lid]
                t = self.tasks[ls["task_id"]]
                t["state"] = "ready"
                t.pop("lease_id", None)
                self.event("lease.expired", "hub", {"lease_id": lid, "task_id": t["id"]})
                n += 1
        return n

    def handle(self, method, path, query, headers, raw):
        """Return (status, body). Never raises."""
        try:
            return self._handle(method, path, query, headers, raw)
        except HubError as e:
            code = self.c["error_codes"][e.code]
            body = {"error": e.code}
            if e.field:
                body["field"] = e.field
            if e.epoch is not None:
                body["epoch"] = e.epoch
            return code, body
        except Exception as e:  # pragma: no cover
            return 500, {"error": "internal"}

    def _handle(self, method, path, query, headers, raw):
        route, args = None, {}
        for r, rx in self.routes:
            m = rx.match(path)
            if m and r["method"] == method:
                if r.get("test_only") and not self.test_mode:
                    continue
                route, args = r, m.groupdict()
                break
        if not route:
            raise HubError("not_found")
        agent = "anonymous"
        if "%s %s" % (method, route["path"]) not in self.c["public_routes"]:
            agent = headers.get(self.c["auth_header"], "")
            if not agent:
                raise HubError("unauthorized")
        fence_route = route["path"].startswith("/fence/")
        if fence_route and agent not in self.c["fence_roles"]:  # the stub's token name is its role
            raise HubError("forbidden")
        qspec = route.get("query", {})
        for k in query:
            if k not in qspec:
                raise HubError("unknown_field", k)
        for k, need in qspec.items():
            if need == "required" and k not in query:
                raise HubError("missing_field", k)
        body = {}
        if route["request"]:
            try:
                body = json.loads(raw) if raw.strip() else {}
            except ValueError:
                raise HubError("bad_request")
            check(self.types[route["request"]], body, self.types)
        key = headers.get(self.c["idempotency_header"])
        with self.lock:
            if key and method == "POST":
                ik = (agent, key)
                if ik in self.idem:
                    return self.idem[ik]
            if route["path"] == "/events":
                return 200, self.events_poll(query)
            if method == "POST" and not fence_route and not route.get("test_only"):
                self.check_epoch(headers)
            self.last_expired = self.expire()
            fn = getattr(self, handler_name(route))
            status, out = fn(agent, args, query, body)
            if key and method == "POST":
                self.idem[(agent, key)] = (status, out)
            return status, out

    def check_epoch(self, headers):
        """v6 (#2134): same rule as modules/hub/hub.py check_epoch, plus the role check."""
        hn, f = self.c["epoch_header"], self.fence
        raw = headers.get(hn)
        try:
            n = f["epoch"] if raw is None else int(raw)
        except ValueError:
            raise HubError("wrong_type", hn)
        if n > f["epoch"] and f["role"] != "fenced":
            self.set_fence("fence.superseded", "hub", f["epoch"], "fenced", {"client_epoch": n})
        if n != f["epoch"] or f["role"] != "primary":
            raise HubError("stale_epoch", hn, f["epoch"])

    def set_fence(self, typ, agent, epoch, role, data):
        old = dict(self.fence)
        self.fence.update(epoch=epoch, role=role, since=self.clock.now())
        self.event(typ, agent, dict(data, epoch=epoch, role=role, was_epoch=old["epoch"], was_role=old["role"]))
        return 200, dict(self.fence)

    def r_get_fence(self, agent, a, q, b):
        return 200, dict(self.fence)

    def r_post_fence_promote(self, agent, a, q, b):
        e = self.fence["epoch"]
        if b["from_epoch"] != e or b["to_epoch"] <= e:
            raise HubError("stale_epoch", "from_epoch", e)
        return self.set_fence("fence.promoted", agent, b["to_epoch"], "primary", {})

    def r_post_fence_demote(self, agent, a, q, b):
        return self.set_fence("fence.demoted", agent, self.fence["epoch"], b["to_role"], {})

    def intq(self, query, k, default):
        if k not in query:
            return default
        try:
            return int(query[k])
        except ValueError:
            raise HubError("wrong_type", k)

    def events_poll(self, query):
        after, wait = self.intq(query, "after", 0), self.intq(query, "wait", 0)
        limit = max(0, min(self.intq(query, "limit", EVENTS_LIMIT), EVENTS_MAX))
        if limit == 0:  # a new follower: no old events, only the newest id (#2352)
            return {"events": [], "last_id": len(self.events)}
        deadline = time.monotonic() + min(wait, 60)  # real seconds: a long-poll is I/O, not hub time
        self.expire()
        while len(self.events) <= after and time.monotonic() < deadline:
            self.lock.wait(deadline - time.monotonic())
            self.expire()
        return {"events": [e for e in self.events if e["id"] > after][:limit],
                "last_id": len(self.events)}

    def r_get_events(self, *a):  # dispatched in _handle, listed so every route has a handler
        raise NotImplementedError

    def get(self, store, id):
        if id not in store:
            raise HubError("not_found")
        return store[id]

    # --- routes: r_METHOD_path. Each returns (status, body) ---
    def r_post_tasks(self, agent, a, q, b):
        t = {"id": self.nid("t"), "title": b["title"], "state": "ready", "created_at": self.clock.now()}
        for k in ("payload", "hold"):
            if k in b:
                t[k] = b[k]
        self.tasks[t["id"]] = t
        self.event("task.created", agent, {"task_id": t["id"]})
        return 201, dict(t)

    def r_get_tasks_id(self, agent, a, q, b):
        return 200, dict(self.get(self.tasks, a["id"]))

    def r_get_tasks(self, agent, a, q, b):
        st = q.get("state")
        return 200, {"tasks": [dict(t) for t in self.tasks.values() if st in (None, t["state"])]}

    def r_post_tasks_id_hold(self, agent, a, q, b):  # v5 (#1943): {hold} sets, {} clears
        t = self.get(self.tasks, a["id"])
        t.pop("hold", None)
        if "hold" in b:
            t["hold"] = b["hold"]
        self.event("task.hold", agent, {"task_id": t["id"], "hold": b.get("hold", "")})
        return 200, dict(t)

    def r_post_tasks_id_claim(self, agent, a, q, b):
        t = self.get(self.tasks, a["id"])
        if t["state"] != "ready":
            raise HubError("conflict")
        ls = {"id": self.nid("l"), "task_id": t["id"], "agent": agent, "expires_at": self.clock.now() + b["ttl"]}
        self.leases[ls["id"]] = ls
        t["state"], t["lease_id"] = "claimed", ls["id"]
        self.event("task.claimed", agent, {"task_id": t["id"], "lease_id": ls["id"]})
        return 201, dict(ls)

    def lease_of(self, agent, id):
        ls = self.get(self.leases, id)  # an expired lease is already gone: 404
        if ls["agent"] != agent:
            raise HubError("forbidden")
        return ls

    def r_post_leases_id_heartbeat(self, agent, a, q, b):
        ls = self.lease_of(agent, a["id"])
        ls["expires_at"] = self.clock.now() + b.get("ttl", DEFAULT_TTL)
        self.event("lease.heartbeat", agent, {"lease_id": ls["id"]})
        return 200, dict(ls)

    def finish(self, agent, id, state, typ, data):
        ls = self.lease_of(agent, id)
        del self.leases[id]
        t = self.tasks[ls["task_id"]]
        t["state"] = state
        t.pop("lease_id", None)
        self.event(typ, agent, dict(data, task_id=t["id"], lease_id=id))
        return 200, dict(t)

    def r_post_leases_id_complete(self, agent, a, q, b):
        return self.finish(agent, a["id"], "done", "task.completed", {"result": b.get("result", {})})

    def r_post_leases_id_release(self, agent, a, q, b):
        return self.finish(agent, a["id"], "ready", "lease.released", {})

    def r_post_deadlines(self, agent, a, q, b):
        d = dict(b, id=self.nid("d"), state="pending")
        self.deadlines[d["id"]] = d
        self.event("deadline.created", agent, {"deadline_id": d["id"]})
        return 201, dict(d)

    def r_get_deadlines(self, agent, a, q, b):
        lim = self.intq(q, "due_before", None)
        return 200, {"deadlines": [dict(d) for d in self.deadlines.values() if lim is None or d["due_at"] < lim]}

    def r_post_deadlines_id_fire(self, agent, a, q, b):
        d = self.get(self.deadlines, a["id"])
        if d["state"] == "fired":
            raise HubError("conflict")
        d["state"] = "fired"
        self.event("deadline.fired", agent, {"deadline_id": d["id"]})
        return 200, dict(d)

    def r_post_pain(self, agent, a, q, b):
        # v2 (#1763): one non-closed case per fingerprint; a repeat merges (store rule, not responder)
        now, fp, subj = self.clock.now(), b.get("fingerprint"), b.get("subject")
        ev = {"evidence": b["evidence"]} if "evidence" in b else {}
        for c in self.cases.values():
            if fp and c.get("fingerprint") == fp and c["state"] != "closed":
                c["signal_count"] += 1
                c["last_ts"] = now
                c["text"] = b["text"]  # #2948: newest text wins
                if subj and subj not in c["subjects"]:
                    c["subjects"].append(subj)
                self.event("case.merged", agent, dict(ev, case_id=c["id"]))
                return 201, dict(c, subjects=list(c["subjects"]))
        c = {k: v for k, v in b.items() if k not in ("subject", "evidence")}
        c.update(id=self.nid("c"), state="open", opened_at=now, signal_count=1,
                 subjects=[subj] if subj else [], first_ts=now, last_ts=now, attempts=0)
        self.cases[c["id"]] = c
        self.event("case.opened", agent, dict(ev, case_id=c["id"]))
        return 201, dict(c, subjects=list(c["subjects"]))

    def r_get_cases(self, agent, a, q, b):
        return 200, {"cases": [dict(c, subjects=list(c["subjects"])) for c in self.cases.values()]}

    def r_post_cases_id_close(self, agent, a, q, b):
        c = self.get(self.cases, a["id"])
        if c["state"] == "closed":
            raise HubError("conflict")
        c["state"] = "closed"
        c["last_ts"] = self.clock.now()
        self.event("case.closed", agent, {"case_id": c["id"], "resolution": b.get("resolution", "")})
        return 200, dict(c)

    def r_post_cases_id_state(self, agent, a, q, b):
        # v3 (#1779): compare-and-set; 409 when the case is not in state `expect` (closing is /close)
        c = self.get(self.cases, a["id"])
        if c["state"] != b["expect"]:
            raise HubError("conflict")
        c.update({k: v for k, v in b.items() if k != "expect"})
        self.event("case.state", agent, {"case_id": c["id"], "state": c["state"], "from": b["expect"]})
        return 200, dict(c, subjects=list(c["subjects"]))

    def r_post_messages(self, agent, a, q, b):
        m = dict(b, id=self.nid("m"), at=self.clock.now())
        m["from"] = agent
        self.messages.append(m)
        self.event("message.sent", agent, {"message_id": m["id"]})
        return 201, dict(m)

    def r_get_messages(self, agent, a, q, b):
        if "unread" in q and q["unread"] != "1":  # v7 (#2725)
            raise HubError("wrong_type", "unread")
        return 200, {"messages": [dict(m) for m in self.messages if m["to"] == q["to"]
                                  and not ("unread" in q and "read_at" in m)]}

    def r_post_messages_id_read(self, agent, a, q, b):  # v7 (#2725): idempotent, first read_at kept
        m = self.get({m["id"]: m for m in self.messages}, a["id"])
        m.setdefault("read_at", self.clock.now())
        self.event("message.read", agent, {"message_id": m["id"]})
        return 200, dict(m)

    def r_post_verdicts(self, agent, a, q, b):
        v = dict(b, id=self.nid("v"), agent=agent, at=self.clock.now())
        self.verdicts.append(v)
        self.event("verdict.recorded", agent, {"verdict_id": v["id"]})
        return 201, dict(v)

    def r_get_verdicts(self, agent, a, q, b):
        return 200, {"verdicts": [dict(v) for v in self.verdicts if v["sha"] == q["sha"]]}

    def r_post_journal(self, agent, a, q, b):
        j = dict(b, id=self.nid("j"), agent=agent, at=self.clock.now())
        self.journal.append(j)
        self.event("journal.added", agent, {"entry_id": j["id"]})
        return 201, dict(j)

    def r_get_journal(self, agent, a, q, b):
        return 200, {"entries": [dict(j) for j in self.journal if j["task"] == q["task"]]}

    def r_get_health(self, agent, a, q, b):
        return 200, {"ok": True, "contract_version": self.c["version"],
                     "epoch": self.fence["epoch"], "role": self.fence["role"]}

    def r_get_time(self, agent, a, q, b):
        return 200, {"now": self.clock.now()}

    def r_get_status(self, agent, a, q, b):  # read-only summary (#1820), same rules as routes.py
        now, out = self.clock.now(), {}
        for st in ("ready", "claimed", "done"):
            out["tasks_" + st] = sum(1 for t in self.tasks.values() if t["state"] == st)
        due = [d for d in self.deadlines.values() if d["state"] == "pending" and d["due_at"] < now + DAY]
        out["deadlines_due"] = [dict(d) for d in sorted(due, key=lambda d: d["due_at"])]
        out["cases_open"] = [dict(c) for c in self.cases.values() if c["state"] != "closed"]
        out["slots_busy"] = len(self.leases)
        out["slots_free"] = max(0, WORKER_SLOTS - len(self.leases))
        out["now"] = now
        if self.events:
            out["last_tick_at"] = self.events[-1]["at"]
        return 200, out

    def r_post_expire(self, agent, a, q, b):
        return 200, {"expired": self.last_expired}  # the sweep already ran for this call

    def r_post_test_advance(self, agent, a, q, b):
        self.clock.advance(b["seconds"])
        return 200, {"now": self.clock.now()}

    def r_post_test_reset(self, agent, a, q, b):
        self.reset()
        return 200, {}


def make_server(path, hub):
    class H(http.server.BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, *a):
            pass

        def do(self):
            from urllib.parse import urlsplit, parse_qsl
            u = urlsplit(self.path)
            n = int(self.headers.get("Content-Length") or 0)
            raw = self.rfile.read(n).decode("utf-8", "replace") if n else ""
            status, body = hub.handle(self.command, u.path, dict(parse_qsl(u.query)), self.headers, raw)
            data = json.dumps(body).encode()
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.send_header(hub.c["epoch_header"], str(hub.fence["epoch"]))
            self.end_headers()
            self.wfile.write(data)

        do_GET = do_POST = do_PUT = do_DELETE = do

    class S(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
        daemon_threads = True
        request_queue_size = 128  # default 5: 10 racing clients got EAGAIN

        def get_request(self):
            req, _ = super().get_request()
            return req, ("local", 0)

    if os.path.exists(path):
        os.unlink(path)
    return S(path, H)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--socket", required=True)
    ap.add_argument("--test-mode", action="store_true")
    a = ap.parse_args()
    clock_file = os.environ.get("HUB_CLOCK_FILE")
    with open(CONTRACT) as f:
        contract = json.load(f)
    hub = Hub(contract, Clock(clock_file), a.test_mode or bool(clock_file))
    make_server(a.socket, hub).serve_forever()


if __name__ == "__main__":
    main()
