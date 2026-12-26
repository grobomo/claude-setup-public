#!/usr/bin/env python3
"""Pain scorer tick (#3124). usage: python3 -I tests/pain/test_pain_scorer_tick.py"""
import json, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SC = os.path.join(HERE, "..", "..", "modules", "pain", "scorer")
sys.path.insert(0, SC)
import pain_chain as C  # noqa: E402

TICK = os.path.join(SC, "tick.py")
PRS = [{"number": 1, "title": "a", "mergedAt": "2026-12-01T00:00:00Z"},
       {"number": 2, "title": "Revert a", "mergedAt": "2026-12-02T00:00:00Z"},
       {"number": 3, "title": "open", "mergedAt": None}]


class T(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.d = td.name
        self.prs = os.path.join(self.d, "prs.json")
        json.dump(PRS, open(self.prs, "w"))
        self.chain = os.path.join(self.d, "chain-0001.log")

    def run_tick(self):
        return subprocess.run([sys.executable, "-I", TICK, "--state", self.d,
                               "--prs", self.prs], capture_output=True, text=True)

    def lines(self):
        return [json.loads(l) for l in open(self.chain)]

    def test_two_ticks(self):
        self.assertEqual(self.run_tick().returncode, 0)
        self.assertEqual(self.run_tick().returncode, 0)
        ls = self.lines()
        self.assertEqual([l["data"]["seq"] for l in ls], [1, 2])
        self.assertEqual((ls[0]["data"]["merged"], ls[0]["data"]["reverted"]), (2, 1))
        self.assertEqual(C.verify(self.chain), (True, None))

    def test_edited_chain_refused(self):
        self.run_tick(); self.run_tick()
        t = open(self.chain).read().replace('"merged":2', '"merged":9', 1)
        open(self.chain, "w").write(t)
        r = self.run_tick()
        self.assertEqual(r.returncode, 1)
        self.assertEqual(open(self.chain).read(), t)

    def stub(self, out, rc=0):
        b = os.path.join(self.d, "bin"); os.makedirs(b, exist_ok=True)
        f = os.path.join(b, "lsattr")
        open(f, "w").write("#!/bin/sh\necho '%s'\nexit %d\n" % (out, rc))
        os.chmod(f, 0o755)
        env = dict(os.environ, PATH=b + ":" + os.environ["PATH"])
        return subprocess.run([sys.executable, "-I", TICK, "--state", self.d,
                               "--prs", self.prs], capture_output=True,
                              text=True, env=env).stdout

    def test_chain_sealed(self):
        self.assertIn("chain: sealed\n", self.stub("-----a--------e------- x"))

    def test_chain_unsealed_no_a(self):
        self.assertIn("chain: unsealed\n", self.stub("--------------e------- x"))

    def test_chain_unsealed_on_error(self):
        self.assertIn("chain: unsealed\n", self.stub("-----a-------", 1))

    def test_chain_unsealed_no_lsattr(self):
        env = dict(os.environ, PATH=self.d)
        r = subprocess.run([sys.executable, "-I", TICK, "--state", self.d,
                            "--prs", self.prs], capture_output=True,
                           text=True, env=env)
        self.assertIn("chain: unsealed\n", r.stdout)

    def test_bad_pr_list(self):
        open(self.prs, "w").write("not json")
        self.assertEqual(self.run_tick().returncode, 2)
        self.assertFalse(os.path.exists(self.chain))


class Seg(T):
    """Segments (#3323, part of #1728)."""
    VERIFY = os.path.join(HERE, "..", "..", "tools", "verify-pain-chain")

    def test_old_chain_log_renamed(self):
        old = os.path.join(self.d, "chain.log")
        C.append(old, {"seq": 1, "merged": 1, "reverted": 0, "ts": "t"})
        first = open(old).read()
        self.assertEqual(self.run_tick().returncode, 0)
        self.assertFalse(os.path.exists(old))
        self.assertEqual(os.listdir(self.d).count("chain-0001.log"), 1)
        t = open(self.chain).read()
        self.assertTrue(t.startswith(first))
        self.assertEqual([l["data"]["seq"] for l in self.lines()], [1, 2])
        r = subprocess.run([sys.executable, "-I", self.VERIFY, self.d],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_fresh_dir(self):
        self.assertEqual(self.run_tick().returncode, 0)
        self.assertEqual(self.lines()[0]["data"]["seq"], 1)

    def test_full_segment_rotates(self):
        self.run_tick(); self.run_tick()
        keep = C.SEG_LIMIT
        C.SEG_LIMIT = 2
        self.addCleanup(setattr, C, "SEG_LIMIT", keep)
        import importlib.util
        spec = importlib.util.spec_from_file_location("tk", TICK)
        tk = importlib.util.module_from_spec(spec); spec.loader.exec_module(tk)
        orig = C.append_segment
        tk.pain_chain.append_segment = lambda d, x: orig(d, x, limit=2)
        code, _ = tk.tick(self.d, {"merged": 2, "reverted": 1})
        self.assertEqual(code, 0)
        last1 = open(self.chain).read().splitlines()[-1]
        l = json.loads(open(os.path.join(self.d, "chain-0002.log")).readline())
        self.assertEqual(l["prev"], C._hash(last1))
        self.assertEqual((l["data"]["seq"], l["data"]["segment"]), (3, 2))
        code, _ = tk.tick(self.d, {"merged": 2, "reverted": 1})
        ls = open(os.path.join(self.d, "chain-0002.log")).read().splitlines()
        self.assertEqual(json.loads(ls[-1])["data"]["seq"], 4)
        self.assertEqual(C.verify_dir(self.d), (True, None))

    def test_edit_in_full_segment_refused(self):
        self.run_tick(); self.run_tick()
        t = open(self.chain).read().replace('"merged":2', '"merged":9', 1)
        open(self.chain, "w").write(t)
        r = self.run_tick()
        self.assertEqual(r.returncode, 1)
        self.assertIn("chain broken at segment 1 line 2: nothing appended",
                      r.stderr)
        self.assertEqual(open(self.chain).read(), t)


class R(T):
    """--rewards DIR (#3187): score.json by temp file and rename."""
    def setUp(self):
        super().setUp()
        self.rw = os.path.join(self.d, "rw")
        os.mkdir(self.rw)

    def run_tick(self):
        return subprocess.run([sys.executable, "-I", TICK, "--state", self.d,
                               "--prs", self.prs, "--rewards", self.rw],
                              capture_output=True, text=True)

    def test_score_json(self):
        self.assertEqual(self.run_tick().returncode, 0)
        self.run_tick()
        p = os.path.join(self.rw, "score.json")
        j = json.load(open(p))
        self.assertEqual((j["seq"], j["merged"], j["reverted"]), (2, 2, 1))
        self.assertEqual(j["ts"], self.lines()[-1]["data"]["ts"])
        self.assertEqual(os.stat(p).st_mode & 0o777, 0o640)
        self.assertEqual(sorted(os.listdir(self.rw)), ["score.json", "seal.json"])

    def test_broken_chain_writes_nothing(self):
        T.run_tick(self); T.run_tick(self)
        t = open(self.chain).read().replace('"merged":2', '"merged":9', 1)
        open(self.chain, "w").write(t)
        self.assertEqual(self.run_tick().returncode, 1)
        self.assertEqual(os.listdir(self.rw), [])

    def test_unwritable_dir_exits_4_keeps_line(self):
        os.rmdir(self.rw)
        self.assertEqual(self.run_tick().returncode, 4)
        self.assertEqual(len(self.lines()), 1)


class P(unittest.TestCase):
    """PAIN_SCORER_PUSH (#3160): new line piped to CMD; failure exits 3."""
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.d = td.name
        self.prs = os.path.join(self.d, "prs.json")
        json.dump(PRS, open(self.prs, "w"))
        self.chain = os.path.join(self.d, "chain-0001.log")
        self.got = os.path.join(self.d, "got")

    def fake(self, body):
        p = os.path.join(self.d, "push.sh")
        open(p, "w").write("#!/bin/sh\n" + body + "\n"); os.chmod(p, 0o755)
        return p

    def run_tick(self, push, timeout=None):
        env = {"PATH": "/usr/bin:/bin", "PAIN_SCORER_PUSH": push}
        if timeout:
            env["PAIN_SCORER_PUSH_TIMEOUT"] = timeout
        return subprocess.run([sys.executable, "-I", TICK, "--state", self.d,
                               "--prs", self.prs], capture_output=True,
                              text=True, env=env)

    def test_push_gets_new_line(self):
        cmd = "%s %s" % (self.fake('cat >> "$1"'), self.got)
        self.assertEqual(self.run_tick(cmd).returncode, 0)
        self.assertEqual(self.run_tick(cmd).returncode, 0)
        self.assertEqual(open(self.got).read(), open(self.chain).read())

    def test_failed_push_keeps_line(self):
        r = self.run_tick(self.fake("cat >/dev/null; exit 7"))
        self.assertEqual(r.returncode, 3, r.stderr)
        self.assertIn("push failed: exit 7", r.stderr)
        self.assertEqual(len(open(self.chain).readlines()), 1)
        self.assertEqual(C.verify(self.chain), (True, None))

    def test_timed_out_push_keeps_line(self):
        r = self.run_tick(self.fake("exec sleep 5"), timeout="0.5")
        self.assertEqual(r.returncode, 3, r.stderr)
        self.assertIn("push failed: timeout", r.stderr)
        self.assertEqual(len(open(self.chain).readlines()), 1)

    def test_bad_timeout_means_60(self):
        """#3163: a bad PAIN_SCORER_PUSH_TIMEOUT -> 60, push still runs."""
        cmd = "%s %s" % (self.fake('cat >> "$1"'), self.got)
        for i, bad in enumerate(["abc", "-1", "nan", "inf", "0", " ", "1e300"]):
            with self.subTest(timeout=bad):
                r = self.run_tick(cmd, timeout=bad)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertNotIn("Traceback", r.stderr)
                self.assertEqual(len(open(self.got).readlines()), i + 1)
        self.assertEqual(open(self.got).read(), open(self.chain).read())

    def test_doc_lists_too_large(self):
        """#3165: the module docstring names 1e6+ as bad."""
        with open(TICK) as f:
            doc = f.read().split('"""')[1]
        self.assertIn("too large (1e6 or more)", " ".join(doc.split()))

    def test_missing_cmd_exits_3(self):
        r = self.run_tick(os.path.join(self.d, "nope"))
        self.assertEqual(r.returncode, 3)
        self.assertEqual(len(open(self.chain).readlines()), 1)


FAKE = """#!/bin/sh
echo "$PWD|$GH_TOKEN|$*" >> "$FAKE_LOG"
case "$*" in
*Revert*) if echo "$*" | grep -q page=1; then
  echo '{"total_count":3,"items":[{"title":"Revert x"},{"title":"fix Revert y"},{"title":"Revert z"}]}'
  else echo '{"items":[]}'; fi;;
*) echo '{"total_count":2566,"items":[]}';;
esac
"""


class G(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.d = td.name
        bd = os.path.join(self.d, "bin"); os.mkdir(bd)
        gh = os.path.join(bd, "gh")
        open(gh, "w").write(FAKE); os.chmod(gh, 0o755)
        self.log = os.path.join(self.d, "log")
        self.cred = os.path.join(self.d, "cred"); os.mkdir(self.cred)
        self.env = {"PATH": bd + ":/usr/bin:/bin", "FAKE_LOG": self.log}
        self.chain = os.path.join(self.d, "chain-0001.log")

    def run_tick(self, *args, env=None):
        e = dict(self.env, **(env or {}))
        return subprocess.run([sys.executable, "-I", TICK, "--state", self.d,
                               *args], capture_output=True, text=True, env=e)

    def test_repo_counts_cwd_argv(self):
        r = self.run_tick("--repo", "o/n")
        self.assertEqual(r.returncode, 0, r.stderr)
        d = json.loads(open(self.chain).readline())["data"]
        self.assertEqual((d["merged"], d["reverted"]), (2566, 2))
        log = open(self.log).read()
        self.assertIn("repo:o/n is:pr is:merged", log)
        self.assertTrue(all(l.startswith("/|") for l in log.splitlines()))

    def test_env_fallback(self):
        r = self.run_tick(env={"PAIN_SCORER_REPO": "o/n"})
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("repo:o/n", open(self.log).read())

    def test_no_repo(self):
        r = self.run_tick()
        self.assertEqual(r.returncode, 2)
        self.assertIn("no repo: set --repo or PAIN_SCORER_REPO", r.stderr)
        self.assertFalse(os.path.exists(self.chain))

    def test_token_in_env_not_argv(self):
        open(os.path.join(self.cred, "pain-scorer-github"), "w").write("sekrit\n")
        r = self.run_tick("--repo", "o/n", env={"CREDENTIALS_DIRECTORY": self.cred})
        self.assertEqual(r.returncode, 0, r.stderr)
        for l in open(self.log).read().splitlines():
            cwd, tok, argv = l.split("|", 2)
            self.assertEqual(tok, "sekrit")
            self.assertNotIn("sekrit", argv)
        self.assertNotIn("sekrit", r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()
