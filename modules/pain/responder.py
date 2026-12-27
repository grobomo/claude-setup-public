#!/usr/bin/env python3
"""Pain responder core (#1779, Phase 3 step 3). Stdlib only, a hub client.

usage: responder.py [--socket PATH] [--name NAME] [--once]

Plain code, not an LLM (plan: wiki/plans/rebuild-phase-3.md, "Responder").
- Merge: the hub keeps one non-closed case per fingerprint (contract v2), so a
  repeat signal only raises signal_count; the responder sees the case is past
  `open` and does nothing.
- Open: for a case in `open` it claims the case, then sets owner, runbook and
  deadline from modules/pain/catalog.json and state `runbook` in one
  compare-and-set (POST /cases/{id}/state, contract v3). Two responders: one
  wins the claim, the other skips.
- Claim: a hub task "pain.case" per case (same Idempotency-Key from every
  responder, so one task) and its lease. A responder killed with -9 leaves the
  lease; it expires on the hub clock and the next responder takes over.
- Resume: a case in `runbook` (its responder died) runs the runbook again
  (runbooks are idempotent, step 4) and moves on. No state of its own: on start
  it reads GET /cases, then follows GET /events.
- After the runbook: state `verifying`, then verify.py runs the kind's sensor: cleared closes the case, not cleared makes it `diagnosing`. A verifying case of a kind with no sensor is closed by the next scan once last_ts (else opened_at) is older than PAIN_QUIET_CLOSE_S (default 1800, #3510). A runbook not in allowlist.txt is never run (case to `diagnosing`, signal runbook_denied to the self-pain spool).
- Heartbeat: a task "pain.responder.heartbeat" per responder name, leased with
  HB_TTL and renewed every HB_TTL/2. stale_responders() lists names whose lease
  expired (the Phase 2 clock reads it; until then the test scenario does).
- Self-pain: a case whose source starts with "pain.responder" is never
  handled here (spool.py sends those to the clock's file).
Nothing runs it live yet: Phase 5 wires it.
"""
import argparse, http.client, json, os, re, socket, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "hub"))
import client_env, spool, verify  # noqa: E402
TOKEN = "pain.responder"  # source-name prefix; the hub token comes from client_env
_TOKEN = []  # cached client_env.token(), read on first call
CASE_TTL, HB_TTL, RUNBOOK_TIMEOUT = 300, 120, 300
HB_TITLE = "pain.responder.heartbeat"


class _Conn(http.client.HTTPConnection):
    def __init__(self, path):
        super().__init__("localhost", timeout=70)
        self._path = path

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(70)
        self.sock.connect(self._path)


def call(sock, method, path, body=None, key=None):
    """(status, JSON). Raises OSError when the hub is unreachable."""
    if not _TOKEN:
        _TOKEN.append(client_env.token())
    h = {"X-Agent-Token": _TOKEN[0], "Content-Type": "application/json"}
    if key:
        h["Idempotency-Key"] = key
    c = _Conn(sock)
    try:
        c.request(method, path, body=None if body is None else json.dumps(body), headers=h)
        r = c.getresponse()
        raw = r.read()
    except http.client.HTTPException as e:
        raise OSError(str(e))
    finally:
        c.close()
    return r.status, (json.loads(raw) if raw else None)


def log(msg):
    print("pain-responder: %s" % msg, file=sys.stderr, flush=True)


def read_allowlist(path):
    with open(path) as f:
        return {ln.strip() for ln in f if ln.strip() and not ln.startswith("#")}


def stale_responders(sock):
    """Names of responders whose heartbeat lease expired (task back to ready)."""
    st, out = call(sock, "GET", "/tasks?state=ready")
    return sorted(t.get("payload", {}).get("name", "?") for t in out["tasks"] if t["title"] == HB_TITLE)


class Responder:
    def __init__(self, sock, name="r1", catalog=None, runbook_dir=None, allowlist=None, clock=time.time):
        self.clock = clock
        self.sock, self.name = sock, name
        with open(catalog or os.path.join(HERE, "catalog.json")) as f:
            self.cat = json.load(f)
        self.runbook_dir = runbook_dir or os.environ.get("PAIN_RUNBOOK_DIR") or os.path.join(HERE, "runbooks")
        self.allow = read_allowlist(allowlist or os.environ.get("PAIN_ALLOWLIST") or os.path.join(HERE, "allowlist.txt"))
        self.hb_lease = None

    def lease(self, title, payload, key, ttl):
        """Create (idempotent) and claim a task. The lease, or None if someone holds it."""
        st, t = call(self.sock, "POST", "/tasks", {"title": title, "payload": payload}, key=key)
        if st != 201 or t["state"] != "ready":
            st, t = call(self.sock, "GET", "/tasks/%s" % t["id"])
            if t["state"] != "ready":
                return None
        st, ls = call(self.sock, "POST", "/tasks/%s/claim" % t["id"], {"ttl": ttl})
        return ls if st == 201 else None

    def heartbeat(self):
        if self.hb_lease:
            st, _ = call(self.sock, "POST", "/leases/%s/heartbeat" % self.hb_lease["id"], {"ttl": HB_TTL})
            if st == 200:
                return
        self.hb_lease = self.lease(HB_TITLE, {"name": self.name}, "pain-hb-" + self.name, HB_TTL)

    def plan(self, case):
        """owner, runbook, deadline from the catalog (unknown kind: manager, diagnose-only)."""
        row = self.cat["kinds"].get(case["kind"]) or dict(self.cat["unknown_kind"], deadline_min=60)
        return {"owner": row["owner"], "runbook": row["runbook"],
                "deadline": case["opened_at"] + 60 * row["deadline_min"]}

    def set_state(self, case, state, **fields):
        st, out = call(self.sock, "POST", "/cases/%s/state" % case["id"], dict(fields, state=state, expect=case["state"]))
        if st != 200:
            raise RuntimeError("case %s: %s -> %s refused (%s)" % (case["id"], case["state"], state, st))
        return out

    def run_runbook(self, case):
        name = case.get("runbook", "")
        path = os.path.join(self.runbook_dir, name)
        if (name not in self.allow or name not in self.cat["runbooks"] or not re.match(r"^[a-z-]+$", name)
                or not os.path.isfile(path)):
            log("case %s: runbook %r refused (not in the allow-list)" % (case["id"], name))
            return "denied"
        try:
            p = subprocess.run(["timeout", str(RUNBOOK_TIMEOUT), path, case["id"]], capture_output=True,
                               text=True, stdin=subprocess.DEVNULL,
                               env=dict(os.environ, PAIN_HUB_SOCKET=self.sock))
        except OSError as e:
            log("case %s: runbook %s did not start: %s" % (case["id"], name, e))
            return None
        log("case %s: runbook %s exit %d" % (case["id"], name, p.returncode))
        return p.returncode  # a failed runbook is not an escalation; the sensor decides (step 4)

    def handle(self, case):
        """One case. Returns what happened: self, skip, busy, done."""
        if (case.get("source") or "").startswith(TOKEN):
            return "self"
        if case["state"] == "verifying":
            row = self.cat["kinds"].get(case["kind"])
            r = verify.quiet_close(lambda path, body: call(self.sock, "POST", path, body), case, row, self.clock())
            return "done" if r == "closed" else "skip"
        if case["state"] not in ("open", "runbook"):
            return "skip"  # merged into a case already handled, or a later step owns it
        ls = self.lease("pain.case", {"case_id": case["id"]}, "pain-case-" + case["id"], CASE_TTL)
        if not ls:
            return "busy"
        try:
            if case["state"] == "open":
                case = self.set_state(case, "runbook", attempts=case.get("attempts", 0) + 1, **self.plan(case))
            else:
                log("case %s: resuming in state runbook" % case["id"])
            if self.run_runbook(case) == "denied":
                self.set_state(case, "diagnosing")  # never run it; step 5 diagnoses
                spool.append("pain-denied-" + case["id"], {"kind": "runbook_denied", "source": "pain.responder",
                             "text": "runbook %s refused for case %s" % (case.get("runbook"), case["id"])})
            else:
                case = self.set_state(case, "verifying")
                row = self.cat["kinds"].get(case["kind"])
                verify.check(lambda path, body: call(self.sock, "POST", path, body), case, row)
            call(self.sock, "POST", "/leases/%s/complete" % ls["id"], {})
            return "done"
        except RuntimeError as e:
            log(str(e))
            call(self.sock, "POST", "/leases/%s/release" % ls["id"], {})
            return "busy"

    def scan(self):
        st, out = call(self.sock, "GET", "/cases")
        return {c["id"]: self.handle(c) for c in out["cases"] if c["state"] != "closed"}

    def run(self, once=False, wait=30):
        backoff, hb_due = 1, 0.0
        cursor = None  # set from the hub's newest event id; old events are not replayed (#2357)
        while True:
            try:
                # Renew only when half of HB_TTL has passed: the renewal writes a
                # lease.heartbeat event that would end our own /events wait (#2349).
                if once or time.monotonic() >= hb_due:
                    self.heartbeat()
                    hb_due = time.monotonic() + HB_TTL / 2
                if cursor is None and not once:
                    # Before the scan: an event after this point is followed, and
                    # the scan covers every case from before it.
                    st, out = call(self.sock, "GET", "/events?limit=0")
                    cursor = out["last_id"]
                self.scan()
                if once:
                    return
                left = max(1, int(hb_due - time.monotonic() + 0.999))
                st, out = call(self.sock, "GET", "/events?after=%d&wait=%d" % (cursor, min(wait, left)))
                if out["events"]:
                    cursor = out["events"][-1]["id"]
                backoff = 1
            except OSError as e:
                if once:
                    raise
                log("hub unreachable (%s), retry in %d s" % (e, backoff))
                time.sleep(backoff)
                backoff = min(backoff * 2, 60)


def main():
    ap = argparse.ArgumentParser(description="Pain responder core (#1779).")
    ap.add_argument("--socket", default=client_env.socket_path())
    ap.add_argument("--name", default="r1")
    ap.add_argument("--once", action="store_true", help="one heartbeat and scan, then exit")
    a = ap.parse_args()
    try:
        _TOKEN[:] = [client_env.token()]
    except client_env.ClientEnvError as e:
        # #2213: 78 = EX_CONFIG. The unit's drop-in sets
        # RestartPreventExitStatus=78, so no restart loop.
        print("responder: %s" % e, file=sys.stderr)
        sys.exit(78)
    Responder(a.socket, a.name).run(once=a.once)


if __name__ == "__main__":
    main()
