"""#1638: ensure_resumable un-gzips a chat the cleaner gzipped."""
import gzip, os, shutil, stat, sys, tempfile, time, unittest
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import session_restore as sr

SID = "12046a29-0000-4000-8000-000000000001"


class T(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)
        self.cwd = os.path.join(self.t, "not a repo")  # non-repo cwd, odd chars
        os.makedirs(self.cwd)
        self.pr = os.path.join(self.t, "projects")
        self.d = sr.project_dir(self.cwd, self.pr)
        os.makedirs(self.d)

    def gz(self, data=b'{"a":1}\n'):
        p = os.path.join(self.d, SID + ".jsonl.gz")
        with gzip.open(p, "wb") as f:
            f.write(data)
        os.utime(p, (1, 1))
        return p

    def test_slug(self):
        self.assertEqual(os.path.basename(sr.project_dir("/a/b_c.d", "/p")), "-a-b-c-d")

    def test_restores_gz(self):
        gz = self.gz()
        self.assertTrue(sr.ensure_resumable(SID, self.cwd, self.pr))
        p = os.path.join(self.d, SID + ".jsonl")
        self.assertEqual(open(p, "rb").read(), b'{"a":1}\n')
        self.assertEqual(stat.S_IMODE(os.stat(p).st_mode), 0o600)
        self.assertFalse(os.path.exists(gz))
        self.assertGreater(os.stat(p).st_mtime, time.time() - 60)
        self.assertEqual(os.listdir(self.d), [SID + ".jsonl"])

    def test_plain_untouched(self):
        p = os.path.join(self.d, SID + ".jsonl")
        open(p, "w").write("x")
        self.assertTrue(sr.ensure_resumable(SID, self.cwd, self.pr))
        self.assertEqual(open(p).read(), "x")

    def test_missing_both(self):
        self.assertFalse(sr.ensure_resumable(SID, self.cwd, self.pr))

    def test_bad_sid(self):
        self.assertFalse(sr.ensure_resumable("../x", self.cwd, self.pr))

    def test_symlink_gz_refused(self):
        real = os.path.join(self.t, "real.gz")
        with gzip.open(real, "wb") as f:
            f.write(b"x\n")
        os.symlink(real, os.path.join(self.d, SID + ".jsonl.gz"))
        self.assertFalse(sr.ensure_resumable(SID, self.cwd, self.pr))
        self.assertFalse(os.path.lexists(os.path.join(self.d, SID + ".jsonl")))

    def test_symlink_plain_refused(self):
        os.symlink("/etc/hostname", os.path.join(self.d, SID + ".jsonl"))
        self.assertFalse(sr.ensure_resumable(SID, self.cwd, self.pr))

    def test_corrupt_gz_leaves_no_tmp(self):
        p = os.path.join(self.d, SID + ".jsonl.gz")
        open(p, "wb").write(b"not gzip")
        self.assertFalse(sr.ensure_resumable(SID, self.cwd, self.pr))
        self.assertEqual(os.listdir(self.d), [SID + ".jsonl.gz"])


if __name__ == "__main__":
    unittest.main()
