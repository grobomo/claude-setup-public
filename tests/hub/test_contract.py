#!/usr/bin/env python3
"""Hub contract tests (#1757). usage: test_contract.py [--target stub|hub|SOCKET_PATH] [unittest args]

stub: starts modules/hub/stub/hub-stub.py --test-mode on a temp socket.
hub: starts modules/hub/hub.py --test-mode on a temp socket and database (#1766).
SOCKET_PATH: a running hub started in test mode (the real hub, Phase 1b).
Checks every route in the contract, validates every answer against its type,
and checks rules 1-6 of wiki/plans/rebuild-phase-1.md.
"""
import http.client, json, os, shutil, socket, subprocess, sys, tempfile, threading, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
CONTRACT = json.load(open(os.path.join(ROOT, "modules", "hub", "contract", "hub-api.json")))
TYPES = CONTRACT["types"]
PY = {"string": str, "integer": int, "boolean": bool, "object": dict, "array": list}
SOCK = None
HEADERS = {}  # response headers of the last call (v6: X-Hub-Epoch)
SEEN = set()  # (METHOD, contract path) of every route exercised
ROUTES = {(r["method"], r["path"]): r for r in CONTRACT["routes"]}


def validate(name, v, where=""):
    """Return a list of problems with v against contract type name."""
    t, bad = TYPES[name], []
    if not isinstance(v, dict):
        return [where + ": not an object"]
    for k in t["required"]:
        if k not in v:
            bad.append("%s: missing %s" % (where, k))
    for k, x in v.items():
        p = t["properties"].get(k)
        if p is None:
            bad.append("%s: extra field %s" % (where, k))
        elif not isinstance(x, PY[p["type"]]) or (p["type"] == "integer" and isinstance(x, bool)):
            bad.append("%s.%s: wrong type" % (where, k))
        elif "enum" in p and x not in p["enum"]:
            bad.append("%s.%s: not in enum" % (where, k))
        elif p["type"] == "array":
            for i, it in enumerate(x):
                w = "%s.%s[%d]" % (where, k, i)
                if "$ref" in p["items"]:
                    bad += validate(p["items"]["$ref"], it, w)
                elif not isinstance(it, PY[p["items"]["type"]]):
                    bad.append(w + ": wrong type")
    return bad


class Conn(http.client.HTTPConnection):
    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(15)
        self.sock.connect(SOCK)


def call(method, path, body=None, token="alice", headers=None, raw=None, contract_path=None):
    h = dict(headers or {})
    if token:
        h["X-Agent-Token"] = token
    c = Conn("localhost")
    data = raw if raw is not None else (None if body is None else json.dumps(body))
    c.request(method, path, body=data, headers=h)
    r = c.getresponse()
    txt = r.read()
    HEADERS.clear()
    HEADERS.update(r.getheaders())
    c.close()
    if contract_path:
        SEEN.add((method, contract_path))
    return r.status, (json.loads(txt) if txt else None)


def route(method, cpath, path=None, body=None, **kw):
    """Call a contract route, check status and answer shape, return the answer."""
    r = ROUTES[(method, cpath)]
    st, out = call(method, path or cpath, body, contract_path=cpath, **kw)
    assert st == r["status"], "%s %s -> %s %s" % (method, path or cpath, st, out)
    problems = validate(r["response"], out, cpath)
    assert not problems, problems
    return out


def events():
    return call("GET", "/events?after=0")[1]["events"]


class Contract(unittest.TestCase):
    def setUp(self):
        call("POST", "/_test/reset", {})

    def new_task(self, **kw):
        return route("POST", "/tasks", body=dict(title="t", **kw))

    def claim(self, tid, ttl=600, token="alice"):
        return route("POST", "/tasks/{id}/claim", "/tasks/%s/claim" % tid, {"ttl": ttl}, token=token)

    # --- every route, happy path ---
    def test_tasks_and_leases(self):
        t = self.new_task(payload={"k": 1})
        self.assertEqual(route("GET", "/tasks/{id}", "/tasks/" + t["id"])["state"], "ready")
        self.assertEqual(len(route("GET", "/tasks")["tasks"]), 1)
        route("GET", "/tasks", "/tasks?state=done")
        ls = self.claim(t["id"])
        self.assertEqual(route("GET", "/tasks", "/tasks?state=claimed")["tasks"][0]["lease_id"], ls["id"])
        hb = route("POST", "/leases/{id}/heartbeat", "/leases/%s/heartbeat" % ls["id"], {"ttl": 5000})
        self.assertGreater(hb["expires_at"], ls["expires_at"])
        done = route("POST", "/leases/{id}/complete", "/leases/%s/complete" % ls["id"], {"result": {"ok": True}})
        self.assertEqual(done["state"], "done")
        t2 = self.new_task()
        l2 = self.claim(t2["id"])
        self.assertEqual(route("POST", "/leases/{id}/release", "/leases/%s/release" % l2["id"], {})["state"], "ready")

    def test_deadlines(self):
        d = route("POST", "/deadlines", body={"due_at": 100, "note": "n"})
        self.assertEqual(len(route("GET", "/deadlines", "/deadlines?due_before=200")["deadlines"]), 1)
        self.assertEqual(len(route("GET", "/deadlines", "/deadlines?due_before=50")["deadlines"]), 0)
        self.assertEqual(route("POST", "/deadlines/{id}/fire", "/deadlines/%s/fire" % d["id"], {})["state"], "fired")
        self.assertEqual(call("POST", "/deadlines/%s/fire" % d["id"], {})[0], 409)

    def test_cases(self):
        c = route("POST", "/pain", body={"kind": "k", "text": "x"})
        self.assertEqual(route("GET", "/cases")["cases"][0]["id"], c["id"])
        self.assertEqual(route("POST", "/cases/{id}/close", "/cases/%s/close" % c["id"], {"resolution": "r"})["state"], "closed")

    def test_repeat_pain_keeps_newest_text(self):  # #2948
        sig = {"kind": "k", "text": "HUB_DB is not set", "fingerprint": "f2948"}
        route("POST", "/pain", body=sig)
        m = route("POST", "/pain", body=dict(sig, text="disk full"))
        self.assertEqual((m["text"], m["signal_count"]), ("disk full", 2))
        self.assertEqual(route("GET", "/cases")["cases"][0]["text"], "disk full")

    def test_v2_pain_fields_and_open_fingerprint_unique(self):  # #1763
        sig = {"kind": "stuck_pr", "text": "x", "source": "merge.sweep", "severity": 2,
               "subject": "PR 1057", "evidence": "e", "fingerprint": "f1"}
        c = route("POST", "/pain", body=sig)
        self.assertEqual((c["signal_count"], c["subjects"], c["fingerprint"]), (1, ["PR 1057"], "f1"))
        self.assertEqual(c["first_ts"], c["last_ts"])
        m = route("POST", "/pain", body=dict(sig, subject="PR 1058"))
        self.assertEqual((m["id"], m["signal_count"], m["subjects"]), (c["id"], 2, ["PR 1057", "PR 1058"]))
        self.assertEqual(route("POST", "/pain", body=sig)["signal_count"], 3)
        self.assertEqual([e["type"] for e in events()][-3:], ["case.opened", "case.merged", "case.merged"])
        self.assertEqual(len(route("GET", "/cases")["cases"]), 1)
        other = route("POST", "/pain", body=dict(sig, fingerprint="f2"))
        self.assertNotEqual(other["id"], c["id"])
        route("POST", "/cases/{id}/close", "/cases/%s/close" % c["id"], {})
        again = route("POST", "/pain", body=sig)  # closed: a new case, not a reopen
        self.assertNotIn(again["id"], (c["id"], other["id"]))
        self.assertEqual(again["signal_count"], 1)
        a, b = route("POST", "/pain", body={"kind": "k", "text": "x"}), route("POST", "/pain", body={"kind": "k", "text": "x"})
        self.assertNotEqual(a["id"], b["id"])  # no fingerprint (v1 callers): never merged

    def test_v2_concurrent_signals_one_case(self):
        res = []
        ths = [threading.Thread(target=lambda i=i: res.append(call("POST", "/pain", {"kind": "k", "text": "x", "fingerprint": "race"}, token="a%d" % i)[1]["id"]))
               for i in range(10)]
        [t.start() for t in ths]
        [t.join() for t in ths]
        self.assertEqual(len(set(res)), 1)
        self.assertEqual(route("GET", "/cases")["cases"][0]["signal_count"], 10)

    def test_v3_case_state_compare_and_set(self):  # #1779
        c = route("POST", "/pain", body={"kind": "k", "text": "x", "fingerprint": "f"})
        p = "/cases/%s/state" % c["id"]
        out = route("POST", "/cases/{id}/state", p, {"state": "runbook", "expect": "open", "owner": "o", "deadline": 9})
        self.assertEqual((out["state"], out["owner"], out["deadline"]), ("runbook", "o", 9))
        self.assertEqual(events()[-1]["type"], "case.state")
        n = len(events())
        st, err = call("POST", p, {"state": "runbook", "expect": "open"})  # the loser of a race
        self.assertEqual((st, err["error"], len(events())), (409, "conflict", n))
        self.assertEqual(call("POST", p, {"state": "closed", "expect": "runbook"})[0], 400)  # close is /close

    def test_v5_task_hold_set_and_clear(self):  # #1943
        t = self.new_task(hold="imported")
        p = "/tasks/%s/hold" % t["id"]
        self.assertEqual(route("GET", "/tasks/{id}", "/tasks/" + t["id"])["hold"], "imported")
        self.assertNotIn("hold", self.new_task())  # absent = not held
        self.assertNotIn("hold", route("POST", "/tasks/{id}/hold", p, {}))
        self.assertNotIn("hold", route("GET", "/tasks/{id}", "/tasks/" + t["id"]))
        self.assertEqual(events()[-1]["type"], "task.hold")
        self.assertEqual(route("POST", "/tasks/{id}/hold", p, {"hold": "parked"})["hold"], "parked")
        self.assertEqual(call("POST", p, {"hold": 1})[0], 400)
        self.assertEqual(call("POST", "/tasks/t-999/hold", {})[0], 404)

    def test_status(self):  # v4 (#1820); details in tests/hub/test_status_route.py
        st = route("GET", "/status")
        self.assertEqual((st["tasks_ready"], st["slots_busy"], st["deadlines_due"]), (0, 0, []))
        self.assertNotIn("sync_lag", st)

    def test_messages_verdicts_journal(self):
        m = route("POST", "/messages", body={"to": "bob", "type": "note", "body": "hi"})
        self.assertEqual(m["from"], "alice")
        self.assertEqual(len(route("GET", "/messages", "/messages?to=bob")["messages"]), 1)
        self.assertEqual(len(route("GET", "/messages", "/messages?to=carol")["messages"]), 0)
        r = route("POST", "/messages/{id}/read", "/messages/%s/read" % m["id"], {})  # v7, #2725
        self.assertIn("read_at", r)
        self.assertEqual(route("GET", "/messages", "/messages?to=bob&unread=1")["messages"], [])
        route("POST", "/verdicts", body={"sha": "abc", "verdict": "approve", "reason": "ok"})
        self.assertEqual(len(route("GET", "/verdicts", "/verdicts?sha=abc")["verdicts"]), 1)
        route("POST", "/journal", body={"task": "t-1", "type": "note", "body": {"a": 1}})
        self.assertEqual(len(route("GET", "/journal", "/journal?task=t-1")["entries"]), 1)

    def test_public_routes_and_events(self):
        h = route("GET", "/health", token=None)
        self.assertEqual(h["contract_version"], CONTRACT["version"])
        self.assertIsInstance(route("GET", "/time", token=None)["now"], int)
        self.new_task()
        self.assertEqual(len(route("GET", "/events", "/events?after=0")["events"]), 1)
        self.assertEqual(route("GET", "/events", "/events?after=1&wait=0")["events"], [])

    def test_events_limit_and_newest(self):
        """#2352: a page holds at most `limit`; limit=0 starts a follower at the newest id."""
        for _ in range(105):
            self.new_task()
        doc = route("GET", "/events", "/events?after=0")
        self.assertEqual((len(doc["events"]), doc["last_id"]), (100, 105))
        self.assertEqual([e["id"] for e in route("GET", "/events", "/events?after=2&limit=3")["events"]], [3, 4, 5])
        self.assertEqual(route("GET", "/events", "/events?limit=0&wait=30"), {"events": [], "last_id": 105})
        self.assertEqual(len(route("GET", "/events", "/events?after=100")["events"]), 5)

    def test_events_long_poll_wakes(self):
        out = []
        th = threading.Thread(target=lambda: out.append(call("GET", "/events?after=0&wait=10")[1]))
        th.start()
        threading.Event().wait(0.3)
        self.new_task()
        th.join(8)
        self.assertEqual(len(out[0]["events"]), 1)

    def test_expire_and_test_routes(self):
        self.assertEqual(route("POST", "/_expire", body={})["expired"], 0)
        t0 = route("GET", "/time", token=None)["now"]
        r = route("POST", "/_test/advance", body={"seconds": 100})
        self.assertEqual(r["now"], t0 + 100)
        self.assertEqual(route("GET", "/time", token=None)["now"], t0 + 100)
        self.new_task()
        route("POST", "/_test/reset", body={})
        self.assertEqual(events(), [])

    # --- rule 1: every write appends exactly one event ---
    def test_rule1_one_event_per_write(self):
        t = self.new_task()
        ls = self.claim(t["id"])
        writes = [
            ("task.created", lambda: self.new_task()),
            ("lease.heartbeat", lambda: route("POST", "/leases/{id}/heartbeat", "/leases/%s/heartbeat" % ls["id"], {})),
            ("deadline.created", lambda: route("POST", "/deadlines", body={"due_at": 1})),
            ("case.opened", lambda: route("POST", "/pain", body={"kind": "k", "text": "x"})),
            ("message.sent", lambda: route("POST", "/messages", body={"to": "b", "type": "t", "body": "x"})),
            ("verdict.recorded", lambda: route("POST", "/verdicts", body={"sha": "s", "verdict": "reject"})),
            ("journal.added", lambda: route("POST", "/journal", body={"task": "t-1", "type": "t"})),
            ("task.completed", lambda: route("POST", "/leases/{id}/complete", "/leases/%s/complete" % ls["id"], {})),
        ]
        for typ, fn in writes:
            before = len(events())
            fn()
            ev = events()
            self.assertEqual(len(ev) - before, 1, typ)
            self.assertEqual(ev[-1]["type"], typ)
        self.assertEqual([e["id"] for e in events()], list(range(1, len(events()) + 1)))

    def test_rule1_every_declared_event_is_emitted(self):
        # a route with "event" in the contract must produce that exact type
        t = self.new_task()
        ls = self.claim(t["id"])
        route("POST", "/leases/{id}/release", "/leases/%s/release" % ls["id"], {})
        route("POST", "/tasks/{id}/hold", "/tasks/%s/hold" % t["id"], {})
        d = route("POST", "/deadlines", body={"due_at": 1})
        route("POST", "/deadlines/{id}/fire", "/deadlines/%s/fire" % d["id"], {})
        c = route("POST", "/pain", body={"kind": "k", "text": "x"})
        route("POST", "/cases/{id}/state", "/cases/%s/state" % c["id"], {"state": "runbook", "expect": "open"})
        route("POST", "/cases/{id}/close", "/cases/%s/close" % c["id"], {})
        route("POST", "/fence/promote", body={"from_epoch": 0, "to_epoch": 1}, token="operator")
        route("POST", "/fence/demote", body={"to_role": "standby"}, token="failover")
        got = {e["type"] for e in events()}
        for r in CONTRACT["routes"]:
            if r.get("event") and r["event"] not in ("task.completed", "lease.heartbeat", "message.sent",
                                                     "message.read", "verdict.recorded", "journal.added"):
                self.assertIn(r["event"], got)

    def test_failed_write_appends_no_event(self):
        self.new_task()
        n = len(events())
        call("POST", "/tasks", {"nope": 1})
        call("POST", "/tasks/t-999/claim", {"ttl": 5})
        self.assertEqual(len(events()), n)

    # --- rule 2: idempotency ---
    def test_rule2_idempotency_key(self):
        h = {"Idempotency-Key": "k1"}
        st1, a = call("POST", "/tasks", {"title": "x"}, headers=h)
        st2, b = call("POST", "/tasks", {"title": "x"}, headers=h)
        self.assertEqual((st1, st2), (201, 201))
        self.assertEqual(a, b)
        self.assertEqual(len(events()), 1)
        self.assertEqual(len(call("GET", "/tasks")[1]["tasks"]), 1)
        call("POST", "/tasks", {"title": "x"}, headers={"Idempotency-Key": "k2"})
        self.assertEqual(len(events()), 2)

    # --- rule 3: claim is atomic ---
    def test_rule3_one_winner(self):
        t = self.new_task()
        res = []
        ths = [threading.Thread(target=lambda i=i: res.append(call("POST", "/tasks/%s/claim" % t["id"], {"ttl": 60}, token="a%d" % i)[0]))
               for i in range(12)]
        [x.start() for x in ths]
        [x.join() for x in ths]
        self.assertEqual(sorted(res), [201] + [409] * 11)
        self.assertEqual(len([e for e in events() if e["type"] == "task.claimed"]), 1)

    # --- rule 4: lease expiry, lazy ---
    def test_rule4_lazy_expiry_on_any_call(self):
        t = self.new_task()
        ls = self.claim(t["id"], ttl=60)
        route("POST", "/_test/advance", body={"seconds": 61})
        route("GET", "/health", token=None)
        self.assertEqual(call("GET", "/tasks/" + t["id"])[1]["state"], "ready")
        self.assertEqual(len([e for e in events() if e["type"] == "lease.expired"]), 1)
        self.assertEqual(call("POST", "/leases/%s/heartbeat" % ls["id"], {})[0], 404)
        self.claim(t["id"])  # claimable again

    def test_rule4_heartbeat_extends_and_expire_sweep(self):
        t = self.new_task()
        ls = self.claim(t["id"], ttl=60)
        route("POST", "/_test/advance", body={"seconds": 50})
        route("POST", "/leases/{id}/heartbeat", "/leases/%s/heartbeat" % ls["id"], {"ttl": 60})
        route("POST", "/_test/advance", body={"seconds": 50})
        self.assertEqual(call("GET", "/tasks/" + t["id"])[1]["state"], "claimed")
        route("POST", "/_test/advance", body={"seconds": 20})
        self.assertEqual(route("POST", "/_expire", body={})["expired"], 1)

    # --- rule 5: the clock object (observable: time only moves by advance) ---
    def test_rule5_time_is_the_hub_clock(self):
        a = call("GET", "/time", token=None)[1]["now"]
        call("POST", "/_test/advance", {"seconds": 86400})
        b = call("GET", "/time", token=None)[1]["now"]
        self.assertGreaterEqual(b - a, 86400)
        self.assertLess(b - a, 86400 + 30)
        t = self.new_task()
        self.assertGreaterEqual(t["created_at"], b)

    # --- rule 6: errors ---
    def test_rule6_unknown_field_is_400_with_name(self):
        for path, body in [("/tasks", {"title": "x", "bogus": 1}), ("/deadlines", {"due_at": 1, "zzz": 1}),
                           ("/pain", {"kind": "k", "text": "t", "q": 1}), ("/_expire", {"x": 1})]:
            st, out = call("POST", path, body)
            self.assertEqual((st, out), (400, {"error": "unknown_field", "field": list(body)[-1]}), path)
        self.assertEqual(call("GET", "/tasks?bogus=1")[1], {"error": "unknown_field", "field": "bogus"})
        self.assertEqual(call("GET", "/messages?to=b&x=1")[0], 400)

    def test_rule6_error_codes(self):
        codes = CONTRACT["error_codes"]
        cases = [
            (call("POST", "/tasks", {})[1:], ({"error": "missing_field", "field": "title"},)),
            (call("POST", "/tasks", {"title": 5})[1:], ({"error": "wrong_type", "field": "title"},)),
            (call("POST", "/deadlines", {"due_at": True})[1:], ({"error": "wrong_type", "field": "due_at"},)),
            (call("POST", "/tasks", raw="{not json")[1:], ({"error": "bad_request"},)),
            (call("GET", "/messages")[1:], ({"error": "missing_field", "field": "to"},)),
            (call("GET", "/tasks/nope")[1:], ({"error": "not_found"},)),
            (call("GET", "/nope")[1:], ({"error": "not_found"},)),
            (call("GET", "/tasks", token=None)[1:], ({"error": "unauthorized"},)),
        ]
        for (out,), (want,) in cases:
            self.assertEqual(out, want)
            self.assertEqual(validate("Error", out), [])
            self.assertIn(out["error"], codes)
        self.assertEqual(call("POST", "/tasks", {"title": 5})[0], codes["wrong_type"])
        self.assertEqual(call("GET", "/tasks", token=None)[0], 401)
        self.assertEqual(call("POST", "/tasks/nope/claim", {"ttl": 1})[0], 404)
        t = self.new_task()
        self.claim(t["id"])
        self.assertEqual(call("POST", "/tasks/%s/claim" % t["id"], {"ttl": 1})[0], 409)

    def test_rule6_other_agent_cannot_touch_lease(self):
        ls = self.claim(self.new_task()["id"])
        self.assertEqual(call("POST", "/leases/%s/complete" % ls["id"], {}, token="mallory")[1], {"error": "forbidden"})

    def test_public_routes_need_no_token_others_do(self):
        for r in CONTRACT["routes"]:
            if r.get("test_only"):
                continue
            pub = "%s %s" % (r["method"], r["path"]) in CONTRACT["public_routes"]
            st, _ = call(r["method"], r["path"].replace("{id}", "x"), {} if r["method"] == "POST" else None, token=None)
            self.assertEqual(st == 401, not pub, r["path"])

    # --- v6: epoch fence (#2134, wiki/plans/rebuild-phase-8.md section 2) ---
    def promote(self, frm, to, token="operator"):
        return call("POST", "/fence/promote", {"from_epoch": frm, "to_epoch": to}, token=token)

    def test_v6_fence_health_and_epoch_header(self):
        f = route("GET", "/fence", token=None)  # public, like /health
        self.assertEqual((f["epoch"], f["role"], f["lease_ok"]), (0, "primary", True))
        h = route("GET", "/health", token=None)
        self.assertEqual((h["epoch"], h["role"]), (0, "primary"))
        self.assertEqual(HEADERS.get("X-Hub-Epoch"), "0")
        self.new_task()
        self.assertEqual([e["epoch"] for e in events()], [0])  # every event row carries the epoch

    def test_v6_promote_needs_role_and_from_epoch(self):
        self.assertEqual(self.promote(0, 1, token="alice"), (403, {"error": "forbidden"}))
        self.assertEqual(events(), [])
        f = route("POST", "/fence/promote", body={"from_epoch": 0, "to_epoch": 2}, token="operator")
        self.assertEqual((f["epoch"], f["role"]), (2, "primary"))
        self.assertEqual(HEADERS.get("X-Hub-Epoch"), "2")
        self.assertEqual(events()[-1]["type"], "fence.promoted")
        for frm, to in [(0, 3), (2, 2), (2, 1)]:  # wrong from_epoch, or not upwards
            self.assertEqual(self.promote(frm, to), (409, {"error": "stale_epoch", "field": "from_epoch", "epoch": 2}))
        self.assertEqual(len(events()), 1)
        self.assertEqual(route("GET", "/health", token=None)["epoch"], 2)

    def test_v6_promote_twice_one_winner(self):
        res = []
        ths = [threading.Thread(target=lambda: res.append(self.promote(0, 1)[0])) for _ in range(6)]
        [x.start() for x in ths]
        [x.join() for x in ths]
        self.assertEqual(sorted(res), [200] + [409] * 5)
        self.assertEqual([e["type"] for e in events()], ["fence.promoted"])

    def test_v6_stale_write_409_no_event(self):
        self.promote(0, 2)
        n = len(events())
        st, out = call("POST", "/tasks", {"title": "x"}, headers={"X-Hub-Epoch": "1"})
        self.assertEqual((st, out), (409, {"error": "stale_epoch", "field": "X-Hub-Epoch", "epoch": 2}))
        self.assertEqual(validate("Error", out), [])
        self.assertEqual(len(events()), n)  # rule 1: no write, no event
        self.assertEqual(call("POST", "/tasks", {"title": "x"}, headers={"X-Hub-Epoch": "x"})[0], 400)
        self.assertEqual(call("POST", "/tasks", {"title": "x"}, headers={"X-Hub-Epoch": "2"})[0], 201)
        self.assertEqual(call("POST", "/tasks", {"title": "x"})[0], 201)  # missing = the hub's own
        self.assertEqual(call("GET", "/tasks", headers={"X-Hub-Epoch": "1"})[0], 200)  # reads never refused
        self.assertEqual(events()[-1]["epoch"], 2)

    def test_v6_higher_epoch_fences_the_hub(self):
        ls = self.claim(self.new_task()["id"], ttl=10)
        st, out = call("POST", "/tasks", {"title": "x"}, headers={"X-Hub-Epoch": "5"})
        self.assertEqual((st, out["error"], out["epoch"]), (409, "stale_epoch", 0))
        self.assertEqual(route("GET", "/fence", token=None)["role"], "fenced")
        self.assertEqual(events()[-1]["type"], "fence.superseded")
        n = len(events())
        self.assertEqual(call("POST", "/tasks/%s/claim" % ls["task_id"], {"ttl": 5})[:2],
                         (409, {"error": "stale_epoch", "field": "X-Hub-Epoch", "epoch": 0}))  # not 500
        call("POST", "/tasks", {"title": "x"}, headers={"X-Hub-Epoch": "6"})  # fenced once, one event
        route("POST", "/_test/advance", body={"seconds": 60})
        self.assertEqual(call("GET", "/tasks/" + ls["task_id"])[1]["state"], "claimed")  # no expiry write
        self.assertEqual(len(events()), n)
        d = route("POST", "/fence/demote", body={"to_role": "standby"}, token="operator")
        self.assertEqual(d["role"], "standby")
        self.assertEqual(events()[-1]["type"], "fence.demoted")
        self.assertEqual(call("POST", "/fence/demote", {"to_role": "primary"}, token="operator")[0], 400)
        self.assertEqual(self.promote(0, 6)[0], 200)
        self.assertEqual(call("POST", "/tasks", {"title": "x"}, headers={"X-Hub-Epoch": "6"})[0], 201)


class ZLast(unittest.TestCase):
    def test_every_route_was_exercised(self):  # named so it sorts after Contract
        missing = [k for k in ROUTES if k not in SEEN]
        self.assertEqual(missing, [])


def main():
    global SOCK
    argv, target = sys.argv[1:], "stub"
    if "--target" in argv:
        i = argv.index("--target")
        target = argv[i + 1]
        del argv[i:i + 2]
    tmp = proc = None
    if target in ("stub", "hub"):
        tmp = tempfile.mkdtemp()
        SOCK = os.path.join(tmp, "hub.sock")
        env = {k: v for k, v in os.environ.items() if k != "HUB_CLOCK_FILE"}
        cmd = {"stub": [os.path.join("stub", "hub-stub.py")],
               "hub": ["hub.py", "--db", os.path.join(tmp, "hub.db")]}[target]  # hub: #1766
        proc = subprocess.Popen([sys.executable, os.path.join(ROOT, "modules", "hub", cmd[0])] + cmd[1:]
                                + ["--socket", SOCK, "--test-mode"], env=env)
        for _ in range(100):
            try:
                s = socket.socket(socket.AF_UNIX)
                s.connect(SOCK)
                s.close()
                break
            except OSError:
                threading.Event().wait(0.1)
    else:
        SOCK = target
    try:
        unittest.main(argv=[sys.argv[0]] + argv, verbosity=1)
    finally:
        if proc:
            proc.kill()
        if tmp:
            shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    main()
