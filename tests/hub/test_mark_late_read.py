"""mark-hub-late-read on the stub hub (#2729).
Usage: python3 -I tests/hub/test_mark_late_read.py
"""
import contextlib, io, os, shutil, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(ROOT, "modules", "hub"))
import test_contract as tc  # noqa: E402
import test_status_route as ts  # noqa: E402
import mark_late_read as m  # noqa: E402


def deadline(fire=False):
    d = tc.route("POST", "/deadlines", body={"due_at": 100})
    if fire:
        tc.route("POST", "/deadlines/{id}/fire", "/deadlines/%s/fire" % d["id"], {})
    return d["id"]


def late(did, typ="deadline-late", to="user"):
    return tc.route("POST", "/messages", body={
        "to": to, "type": typ, "body": "Deadline %s is at 200%% of its time. n" % did})["id"]


def unread():
    return [x["id"] for x in tc.route("GET", "/messages", "/messages?to=user&unread=1")["messages"]]


def run(*args):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        rc = m.main(list(args))
    return rc, out.getvalue()


class Mark(unittest.TestCase):
    def setUp(self):
        tc.call("POST", "/_test/reset", {})

    def test_fired_marked_pending_kept(self):
        a, b = late(deadline(fire=True)), late(deadline())
        self.assertEqual(run()[0], 0)
        self.assertEqual(unread(), [b])
        self.assertNotIn(a, unread())

    def test_missing_deadline_marked(self):
        a = late("d-999")
        run()
        self.assertEqual(unread(), [])
        self.assertTrue(a)

    def test_other_types_untouched(self):
        did = deadline(fire=True)
        n = late(did, typ="note")
        o = late(did, to="manager")
        run()
        self.assertEqual(unread(), [n])
        got = tc.route("GET", "/messages", "/messages?to=manager&unread=1")["messages"]
        self.assertEqual([x["id"] for x in got], [o])

    def test_limit_100_then_50(self):
        did = deadline(fire=True)
        for _ in range(150):
            late(did)
        self.assertIn("marked 100", run()[1])
        self.assertEqual(len(unread()), 50)
        self.assertIn("marked 50", run()[1])
        self.assertEqual(unread(), [])

    def test_dry_run_changes_nothing(self):
        late(deadline(fire=True))
        rc, out = run("--dry-run")
        self.assertEqual(rc, 0)
        self.assertIn("would mark 1", out)
        self.assertEqual(len(unread()), 1)

    def test_bad_flag(self):
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(run("--bogus")[0], 2)


if __name__ == "__main__":
    tmp = tempfile.mkdtemp()
    tc.SOCK, proc = ts.start("stub", tmp)
    os.environ["HUB_SOCKET"], os.environ["HUB_AGENT_TOKEN"] = tc.SOCK, "alice"
    try:
        ok = unittest.TextTestRunner(verbosity=1).run(
            unittest.defaultTestLoader.loadTestsFromTestCase(Mark)).wasSuccessful()
    finally:
        proc.terminate()
        shutil.rmtree(tmp, ignore_errors=True)
    sys.exit(0 if ok else 1)
