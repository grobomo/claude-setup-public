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

    def _fake(self, name, m, jpg=True):
        d = os.path.join(self.tmp, name)
        os.mkdir(d)
        with open(os.path.join(d, "meta.json"), "w") as f:
            json.dump(m, f)
        if jpg:
            open(os.path.join(d, "live.jpg"), "wb").write(b"x")
        return os.path.join(d, "live.jpg")

    def _dead_pid(self):
        p = subprocess.Popen([sys.executable, "-c", "pass"])
        p.wait()
        return p.pid

    def test_meta_has_pid(self):
        self.assertEqual(meta(live_session.start("a", 1))["pid"], os.getpid())

    def test_sigkilled_run_loses_live_jpg(self):
        code = ("import sys, time; sys.path.insert(0, %r); import live_session;"
                "s = live_session.start('x', 5); s.write_frame(b'jpg');"
                "print(s.folder, flush=True); time.sleep(60)" % MOD)
        p = subprocess.Popen([sys.executable, "-I", "-c", code],
                             stdout=subprocess.PIPE, text=True,
                             env=dict(os.environ))
        folder = p.stdout.readline().strip()
        p.kill()
        p.wait()
        jpg = os.path.join(folder, "live.jpg")
        self.assertTrue(os.path.exists(jpg))
        live_session.start("y", 6)
        self.assertFalse(os.path.exists(jpg))

    def test_sweep_leaves_the_rest(self):
        dead = self._dead_pid()
        keep = [
            self._fake("alive", {"ended": False, "pid": os.getpid()}),
            self._fake("nopid", {"ended": False}),
            self._fake("ended", {"ended": True, "pid": dead}),
            self._fake("badpid", {"ended": False, "pid": "x"}),
        ]
        open(os.path.join(self.tmp, "bad"), "w").write("{")
        os.mkdir(os.path.join(self.tmp, "nometa"))
        gone = self._fake("dead", {"ended": False, "pid": dead})
        self._fake("deadnojpg", {"ended": False, "pid": dead}, jpg=False)
        live_session.start("z", 1)
        self.assertFalse(os.path.exists(gone))
        for k in keep:
            self.assertTrue(os.path.exists(k), k)

    def test_permission_error_keeps_frame(self):
        jpg = self._fake("p", {"ended": False, "pid": 1})
        real = os.kill
        def deny(pid, sig):
            raise PermissionError()
        os.kill = deny
        try:
            live_session.start("z", 1)
        finally:
            os.kill = real
        self.assertTrue(os.path.exists(jpg))


if __name__ == "__main__":
    unittest.main()
