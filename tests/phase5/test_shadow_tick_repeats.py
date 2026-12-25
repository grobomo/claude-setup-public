"""Replies shadow tick: a ledger row is posted once; unchecked drafts are logged (#2704).
Run: python3 -I tests/phase5/test_shadow_tick_repeats.py
Env SHADOW_TICK_PATH points at a mutant copy (tools/run-mutation)."""
import contextlib
import importlib.util
import io
import json
import os
import shutil
import sqlite3
import tempfile
import time
import unittest

os.environ["PHASE5_SAMPLE_PCT"] = "100"  # every item, as before the sample (#3070)

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
REL = ("modules", "phase5", "shadow_tick.py")
spec = importlib.util.spec_from_file_location(
    "shadow_tick", os.environ.get("SHADOW_TICK_PATH", os.path.join(ROOT, *REL)))
st = importlib.util.module_from_spec(spec)
st.__dict__["__file__"] = os.path.join(ROOT, *REL)
spec.loader.exec_module(st)
NOW = int(time.time())


class Hub:
    def __init__(self):
        self.rows = []

    def get(self, path):
        return 200, {"cases": []}

    def post(self, path, body, key=None):
        if key and key.startswith("shadow-row-"):
            self.rows.append(key)
        return 201, {"id": "t1"}


class T(unittest.TestCase):
    def setUp(self):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        self.d = d
        self.state = os.path.join(d, "state")
        os.makedirs(os.path.join(self.state, "cutover"))
        with open(os.path.join(self.state, "cutover", "replies"), "w") as f:
            f.write("shadow\n")
        self.db, self.box = os.path.join(d, "s.db"), os.path.join(d, "box")
        c = sqlite3.connect(self.db)
        c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, gh_key TEXT, kind TEXT,"
                  " issue INTEGER, title TEXT, body TEXT, created TEXT, status TEXT,"
                  " note TEXT, repo TEXT, closed_at TEXT)")
        ts = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(NOW - 60))
        c.execute("INSERT INTO items VALUES(1,'k','comment',5,'t','SECRET-BODY',?,'new',NULL,'o/r',NULL)", (ts,))
        c.commit()
        c.close()
        self.hub = Hub()
        st.limiter.read_mem_kb = lambda *a: 8000 * 1024
        for k, v in (("REPLIES_SHADOW_CHECK", "true"), ("PHASE5_DRAFT_MAX", "1")):
            os.environ[k] = v
            self.addCleanup(os.environ.pop, k, None)
        self.addCleanup(os.environ.pop, "PHASE5_DRAFT_CMD", None)
        st.shadow.run = lambda *a: [{"key": k} for k in "abcd"]
        st.ledger.to_journal = lambda r: {"k": r["key"]}

    def tick(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            rows = st.tick(self.hub, self.db, self.box, NOW, self.state)
        return rows, out.getvalue()

    def rows_file(self, keys):
        with open(self.box.rstrip("/") + ".ledger-rows.json", "w") as f:
            json.dump(keys, f)

    def test_known_keys_are_repeats(self):
        self.rows_file(["a", "b", "c"])
        rows, _ = self.tick()
        self.assertEqual(self.hub.rows, ["shadow-row-d"])
        self.assertEqual((len(rows), rows.repeats), (1, 3))

    def test_no_rows_file_posts_all(self):
        rows, _ = self.tick()
        self.assertEqual(len(self.hub.rows), 4)
        self.assertEqual((len(rows), rows.repeats), (4, 0))
        rows, _ = self.tick()  # the file now exists: all repeats
        self.assertEqual((len(rows), rows.repeats), (0, 4))
        self.assertEqual(len(self.hub.rows), 4)

    def drafter(self, body):
        cmd = os.path.join(self.d, "draft")
        with open(cmd, "w") as f:
            f.write("#!/bin/sh\n" + body)
        os.chmod(cmd, 0o755)
        os.environ["PHASE5_DRAFT_CMD"] = cmd

    def test_unchecked_draft_is_kept_and_logged(self):
        self.drafter("echo 'check timeout after 120 s, draft not checked' >&2\n"
                     "echo SECRET-DRAFT\n")
        _, out = self.tick()
        self.assertIn("draft unchecked item-1 try 1: check timeout after 120 s, draft not checked", out)
        self.assertEqual([x["text"] for x in st.ledger.ShadowOutbox(self.box).drafts()],
                         ["SECRET-DRAFT"])
        self.assertNotIn("SECRET", out)

    def test_checked_draft_logs_nothing(self):
        self.drafter("echo 'something else' >&2\necho fine\n")
        _, out = self.tick()
        self.assertNotIn("unchecked", out)

    def test_line_cut_to_200(self):
        self.drafter("echo 'check timeout after %s' >&2\necho d\n" % ("x" * 500))
        _, out = self.tick()
        line = [x for x in out.splitlines() if "unchecked" in x][0]
        self.assertEqual(len(line.split(": ", 1)[1]), 200)


if __name__ == "__main__":
    unittest.main()
