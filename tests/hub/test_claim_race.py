#!/usr/bin/env python3
"""Claim race (#1783): many claimers, one winner per task (rule 3).

1. 1000 threads claim one task: exactly 1 lease (201), 999 times 409, one
   task.claimed event, one lease row.
2. 8 workers claim every task of a list: each task has exactly one winner.
   Default 50 tasks (CI size); CLAIM_RACE_BIG=1 runs 1000 tasks (by hand,
   60-75 s on this host, #2264).
3. A retried claim with the same Idempotency-Key gets the saved answer, no
   second event.
4. Forced window (#2236): the store read is patched so two claims both read
   before either writes. A claim that reads the state outside the lock lets
   both win; the real one gives 201 + conflict. (1000 threads alone cannot
   see this: the read/commit window is too small to overlap.)
Runs a real hub on a unix socket in a temp dir. Stdlib only.
"""
import http.client, json, os, shutil, socket, subprocess, sys, tempfile, threading, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "hub"))
import hub, routes, store  # noqa: E402
HUB = os.path.join(HERE, "..", "..", "modules", "hub", "hub.py")
N = int(os.environ.get("CLAIM_RACE_N", "1000"))
BIG = os.environ.get("CLAIM_RACE_BIG") == "1"
TASKS = int(os.environ.get("CLAIM_RACE_TASKS", "1000" if BIG else "50"))
CONNECT_S = float(os.environ.get("HUB_RACE_CONNECT_S", "90"))


class Conn(http.client.HTTPConnection):
    def __init__(self, sock):
        super().__init__("localhost")
        self.path_ = sock

    def connect(self):
        # The listen queue is short (128): retry until a deadline, not a fixed
        # count, so a loaded host that drains it slowly still passes (#2104).
        end, wait = time.monotonic() + CONNECT_S, 0.01
        while True:
            s = socket.socket(socket.AF_UNIX)
            s.settimeout(60)
            try:
                s.connect(self.path_)
                self.sock = s
                return
            except (BlockingIOError, ConnectionRefusedError, socket.timeout):
                s.close()
                if time.monotonic() >= end:
                    raise OSError("hub unreachable after %s s" % CONNECT_S)
                time.sleep(wait)
                wait = min(wait * 2, 0.2)


class T(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="hub-race-")
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.sock = os.path.join(self.dir, "hub.sock")
        self.proc = subprocess.Popen([sys.executable, HUB, "--socket", self.sock,
                                      "--db", os.path.join(self.dir, "hub.db"), "--test-mode"])
        self.addCleanup(lambda: (self.proc.kill(), self.proc.wait()))
        self.t0 = time.monotonic()
        for _ in range(200):
            if os.path.exists(self.sock):
                break
            time.sleep(0.05)

    def call(self, method, path, body=None, token="w", headers=None):
        c = Conn(self.sock)
        h = {"X-Agent-Token": token}
        h.update(headers or {})
        c.request(method, path, body=None if body is None else json.dumps(body), headers=h)
        r = c.getresponse()
        out = json.loads(r.read() or b"null")
        c.close()
        return r.status, out

    def events(self, etype):
        ev = self.call("GET", "/events?after=0")[1]["events"]
        return [e for e in ev if e["type"] == etype]

    def run_threads(self, jobs):
        """jobs: list of callables; all start together. Returns their results in order."""
        out, gate = [None] * len(jobs), threading.Barrier(len(jobs))

        def run(i):
            gate.wait()
            out[i] = jobs[i]()
        ts = [threading.Thread(target=run, args=(i,)) for i in range(len(jobs))]
        [t.start() for t in ts]
        [t.join() for t in ts]
        return out

    def tearDown(self):
        print("\n%s: %.1f s" % (self.id().split(".")[-1], time.monotonic() - self.t0),
              file=sys.stderr)

    def test_one_task_one_winner(self):
        tid = self.call("POST", "/tasks", {"title": "race"})[1]["id"]
        res = self.run_threads([
            (lambda k=k: self.call("POST", "/tasks/%s/claim" % tid, {"ttl": 600}, token="w%d" % (k % 8)))
            for k in range(N)])
        codes = sorted(s for s, _ in res)
        self.assertEqual(codes.count(201), 1, codes.count(201))
        self.assertEqual(codes.count(409), N - 1)
        self.assertEqual(len(self.events("task.claimed")), 1)

    def test_many_tasks_eight_workers(self):
        tids = [self.call("POST", "/tasks", {"title": "t%d" % i})[1]["id"] for i in range(TASKS)]
        won = {t: [] for t in tids}

        def worker(w):
            for t in tids:
                s, b = self.call("POST", "/tasks/%s/claim" % t, {"ttl": 600}, token="w%d" % w)
                if s == 201:
                    won[t].append(w)
        self.run_threads([(lambda w=w: worker(w)) for w in range(8)])
        self.assertEqual([t for t in tids if len(won[t]) != 1], [])
        self.assertEqual(len(self.events("task.claimed")), TASKS)

    def test_idempotent_retry(self):
        tid = self.call("POST", "/tasks", {"title": "idem"})[1]["id"]
        h = {"Idempotency-Key": "k-1"}
        a = self.call("POST", "/tasks/%s/claim" % tid, {"ttl": 600}, headers=h)
        b = self.call("POST", "/tasks/%s/claim" % tid, {"ttl": 600}, headers=h)
        self.assertEqual(a[0], 201)
        self.assertEqual(a, b)
        self.assertEqual(len(self.events("task.claimed")), 1)

    def test_forced_window_two_claims(self):
        s = store.Store(os.path.join(self.dir, "win.db"), hub.Clock())
        r = routes.Routes(s, threading.Condition(s.lock), None)
        tid = r.r_post_tasks("w", {}, {}, {"title": "x"})[1]["id"]
        gate, orig = threading.Barrier(2), s.read

        def slow_read(sql, args=()):
            rows = orig(sql, args)  # read first, then wait for the other read
            try:
                gate.wait(timeout=3)
            except threading.BrokenBarrierError:
                pass  # a claim that does not read never gets here
            return rows
        s.read = slow_read
        out = [None, None]

        def claim(i):
            try:
                out[i] = r.r_post_tasks_id_claim("w%d" % i, {"id": tid}, {}, {"ttl": 600})[0]
            except routes.HubError as e:
                out[i] = e.code
        ts = [threading.Thread(target=claim, args=(i,)) for i in range(2)]
        [t.start() for t in ts]
        [t.join() for t in ts]
        self.assertEqual(sorted(map(str, out)), ["201", "conflict"], out)


if __name__ == "__main__":
    unittest.main()
