#!/usr/bin/env python3
"""Claim race with a forced window (#2129): a read outside the lock is caught.

test_claim_race.py (1000 threads) cannot see a claim that reads the task
state before the write lock: the window is too small to overlap. Here the
store's read is patched (from the test only) so two claims both finish their
read before either writes. The real claim checks inside the lock and the
transaction, so it never calls that read: one wins (201), one is refused
(HubError conflict). A claim that reads first and trusts it lets both win.
Calls Routes directly (the hub's request lock would hide the race). Stdlib only.
"""
import os, shutil, sys, tempfile, threading, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
HUBDIR = os.path.join(HERE, "..", "..", "modules", "hub")
sys.path.insert(0, HUBDIR)
import hub, routes, store  # noqa: E402


class T(unittest.TestCase):
    def test_two_claims_in_forced_window(self):
        d = tempfile.mkdtemp(prefix="hub-window-")
        self.addCleanup(shutil.rmtree, d, True)
        s = store.Store(os.path.join(d, "hub.db"), hub.Clock())
        r = routes.Routes(s, threading.Condition(s.lock), None)
        tid = r.r_post_tasks("w", {}, {}, {"title": "x"})[1]["id"]
        gate = threading.Barrier(2)
        orig = s.read

        def slow_read(sql, args=()):
            rows = orig(sql, args)  # read first, then wait for the other claim's read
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
