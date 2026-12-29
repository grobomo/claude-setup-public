import json, shutil, os, subprocess, sys, tempfile, unittest
HERE = os.path.dirname(os.path.abspath(__file__))
MOD = os.path.dirname(HERE)
sys.path.insert(0, MOD)
import live_session


def meta(s):
    with open(os.path.join(s.folder, "meta.json")) as f:
        return json.load(f)


class T(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, True)
        os.environ["LIVE_SESSIONS_DIR"] = self.tmp

    def test_two_sessions_separate(self):
        a = live_session.start("claude1", 10)
        b = live_session.start("claude2", 11)
        self.assertNotEqual(a.folder, b.folder)
        a.write_frame(b"\xff\xd8A")
        b.write_frame(b"\xff\xd8B")
        self.assertEqual(open(a.folder + "/live.jpg", "rb").read(), b"\xff\xd8A")
        self.assertEqual(open(b.folder + "/live.jpg", "rb").read(), b"\xff\xd8B")
        self.assertEqual((meta(a)["agent"], meta(a)["card"]), ("claude1", "10"))
        self.assertEqual(meta(b)["agent"], "claude2")
        self.assertIn("start_time", meta(a))
        a.end(); b.end()

    def test_end_marks_only_one(self):
        a = live_session.start("a", 1)
        b = live_session.start("b", 2)
        a.end()
        self.assertTrue(meta(a)["ended"])
        self.assertFalse(meta(b)["ended"])
        b.end()

    def test_frame_rewrite_leaves_no_temp(self):
        a = live_session.start("a", 1)
        a.write_frame(b"1"); a.write_frame(b"22")
        self.assertEqual(sorted(os.listdir(a.folder)), ["live.jpg", "meta.json"])
        a.end()

    def test_atexit_marks_ended(self):
        code = ("import sys; sys.path.insert(0, %r); import live_session;"
                "s = live_session.start('x', 5); print(s.folder)" % MOD)
        out = subprocess.run([sys.executable, "-I", "-c", code],
                             capture_output=True, text=True, check=True,
                             env=dict(os.environ)).stdout.strip()
        with open(os.path.join(out, "meta.json")) as f:
            self.assertTrue(json.load(f)["ended"])


if __name__ == "__main__":
    unittest.main()
