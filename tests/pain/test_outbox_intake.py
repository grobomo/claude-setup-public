#!/usr/bin/env python3
"""Outbox intake into the spool (#2302).
usage: python3 -I tests/pain/test_outbox_intake.py
"""
import contextlib, io, json, os, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "pain"))
import outbox_intake, spool  # noqa: E402


class Intake(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.out = os.path.join(self.tmp.name, "outbox")
        self.sp = os.path.join(self.tmp.name, "spool")
        os.mkdir(self.out)

    def tearDown(self):
        self.tmp.cleanup()

    def put(self, name, obj, raw=None):
        with open(os.path.join(self.out, name), "wb") as f:
            f.write(raw if raw is not None else json.dumps(obj).encode())

    def good(self, name="a.json", key="k1", source="sync.check"):
        self.put(name, {"key": key, "body": {"kind": "x", "text": "t", "source": source}})

    def run_drain(self):
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            r = outbox_intake.drain(self.out, self.sp)
        return r, err.getvalue()

    def lines(self):
        p = os.path.join(self.sp, "spool.jsonl")
        return [json.loads(l) for l in open(p)] if os.path.exists(p) else []

    def test_good_file_lands_once_and_is_removed(self):
        self.good()
        self.assertEqual(self.run_drain()[0], (1, 0, 0))
        self.assertEqual([e["key"] for e in self.lines()], ["k1"])
        self.assertFalse(os.path.exists(os.path.join(self.out, "a.json")))

    def test_replayed_key_not_stored_twice(self):
        self.good("a.json")
        self.run_drain()
        self.good("b.json")  # same key again
        self.assertEqual(self.run_drain()[0], (0, 1, 0))
        self.assertEqual(len(self.lines()), 1)
        self.good("c.json", key="k2")
        self.good("d.json", key="k2")  # twice in one pass
        self.run_drain()
        self.assertEqual(len(self.lines()), 2)

    def test_bad_files_refused_rest_drains(self):
        target = os.path.join(self.tmp.name, "secret.json")
        json.dump({"key": "kl", "body": {"source": "x"}}, open(target, "w"))
        os.symlink(target, os.path.join(self.out, "link.json"))
        self.put("big.json", None, raw=b'{"key":"k","body":{"text":"' + b"a" * 70000 + b'"}}')
        self.put("junk.json", None, raw=b"{not json \xff")
        self.put("nokey.json", {"body": {"source": "x"}})
        self.put("nobody.json", {"key": "k"})
        self.put("list.json", [1])
        self.good("self.json", key="ks", source="pain.responder.x")
        self.good("ok.json", key="kok")
        (st, rep, ref), err = self.run_drain()
        self.assertEqual((st, rep, ref), (1, 0, 7))
        self.assertEqual([e["key"] for e in self.lines()], ["kok"])
        for word in ("symlink", "over 65536", "bad JSON", "missing key", "missing body",
                     "not a JSON object", "self-pain"):
            self.assertIn(word, err)
        self.assertTrue(os.path.exists(target))
        self.assertEqual(sorted(os.listdir(self.out)),
                         ["big.json", "junk.json", "link.json", "list.json", "nobody.json",
                          "nokey.json", "self.json"])
        self.assertFalse(os.path.exists(os.path.join(self.sp, "self-pain.jsonl")))

    def test_fifo_refused_without_hang(self):
        os.mkfifo(os.path.join(self.out, "f.json"))
        self.good()
        self.assertEqual(self.run_drain()[0], (1, 0, 1))

    def test_non_json_names_and_dirs_ignored(self):
        self.put("note.txt", None, raw=b"hi")
        os.mkdir(os.path.join(self.out, "sub.json"))
        self.assertEqual(self.run_drain()[0], (0, 0, 0))

    def test_undeletable_outbox_moves_to_done(self):
        self.good()
        real = os.unlink
        outbox_intake.os.unlink = lambda p: (_ for _ in ()).throw(PermissionError(13, "denied"))
        try:
            self.assertEqual(self.run_drain()[0], (1, 0, 0))
        finally:
            outbox_intake.os.unlink = real
        self.assertTrue(os.path.exists(os.path.join(self.out, "done", "a.json")))
        self.assertEqual(self.run_drain()[0], (0, 0, 0))

    def test_cli(self):
        self.good()
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.assertEqual(outbox_intake.main([self.out, self.sp]), 0)
        self.assertEqual(out.getvalue().strip(), "stored 1, replayed 0, refused 0")


if __name__ == "__main__":
    unittest.main()
