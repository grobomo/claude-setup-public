"""Message read state (#2725): POST /messages/{id}/read and GET /messages?unread=1.

Runs against the stub and the real hub (each started on a temp socket).
Usage: python3 -I tests/hub/test_messages_read.py [--target stub|hub]
"""
import os, shutil, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import test_contract as tc  # noqa: E402  (call, route, validate)
import test_status_route as ts  # noqa: E402  (start)

RD = "/messages/{id}/read"


def send(to="user", body="x"):
    return tc.route("POST", "/messages", body={"to": to, "type": "note", "body": body})


def mark(mid):
    return tc.route("POST", RD, "/messages/%s/read" % mid, {})


def listed(q):
    return [m["id"] for m in tc.route("GET", "/messages", "/messages?" + q)["messages"]]


class Read(unittest.TestCase):
    def setUp(self):
        tc.call("POST", "/_test/reset", {})

    def test_unread_filter(self):
        a, b = send(body="a"), send(body="b")
        self.assertNotIn("read_at", a)  # absent = unread
        r = mark(a["id"])
        self.assertEqual(r["read_at"], tc.route("GET", "/time")["now"])
        self.assertEqual(listed("to=user&unread=1"), [b["id"]])
        self.assertEqual(listed("to=user"), [a["id"], b["id"]])  # default list unchanged
        got = tc.route("GET", "/messages", "/messages?to=user")["messages"]
        self.assertEqual([("read_at" in m) for m in got], [True, False])

    def test_mark_twice_is_fine(self):
        a = send()
        first = mark(a["id"])["read_at"]
        tc.call("POST", "/_test/advance", {"seconds": 30})
        self.assertEqual(mark(a["id"])["read_at"], first)  # first read time kept
        self.assertEqual(tc.events()[-1]["type"], "message.read")
        self.assertEqual(listed("to=user&unread=1"), [])

    def test_unknown_id_404_no_event(self):
        n = len(tc.events())
        st, err = tc.call("POST", "/messages/m-999/read", {})
        self.assertEqual((st, err["error"]), (404, "not_found"))
        self.assertEqual(len(tc.events()), n)

    def test_bad_unread_value_400(self):
        st, err = tc.call("GET", "/messages?to=user&unread=yes")
        self.assertEqual((st, err.get("field")), (400, "unread"))


def main():
    argv = sys.argv[1:]
    targets = ["stub", "hub"]
    if "--target" in argv:
        targets = [argv[argv.index("--target") + 1]]
    ok = True
    for target in targets:
        tmp = tempfile.mkdtemp()
        tc.SOCK, proc = ts.start(target, tmp)
        try:
            print("target:", target)
            suite = unittest.defaultTestLoader.loadTestsFromTestCase(Read)
            ok = unittest.TextTestRunner(verbosity=1).run(suite).wasSuccessful() and ok
        finally:
            proc.kill()
            shutil.rmtree(tmp, ignore_errors=True)
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
