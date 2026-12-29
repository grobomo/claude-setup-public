#!/usr/bin/env python3
"""Tests for the manifest key memory_max (#2604, part of #1728).

1. a job with memory_max runs through systemd-run --scope -p MemoryMax=X
   (--user in the user clock); a job without it runs as before;
2. bad values are a bad manifest;
3. each fold commit's removed MemoryMax value is in that job's manifest.
systemd-run is a stub on PATH that logs its argv and runs the command after the options.
"""
import json, os, subprocess, sys, tempfile, unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "modules", "clock"))
import jobs  # noqa: E402

# fold commit -> (job in modules/clock/user-jobs.d, MemoryMax the commit removed)
# A job later moved to the fast lane (FAST) keeps the cap as a
# MemoryMax property of its 10 s launcher's systemd-run (#4073).
FAST = {"brief-manager-pr"}
FOLDS = {
    "44bfa5a2": ("brief-manager-pr", "2G"),
    "0203ed7b": ("snap-live-app", "600M"),
    "69481446": ("queue-ask", "300M"),
}
STUB = """#!/bin/sh
echo "$@" >> "$STUB_LOG"
while [ $# -gt 0 ]; do
  case "$1" in
    --user|--scope|-q) shift ;;
    -p) shift 2 ;;
    *) break ;;
  esac
done
exec "$@"
"""


class Hub:
    def __init__(self):
        self.pains = []

    def call(self, method, path, body=None, key=None):
        if path == "/pain":
            self.pains.append(body)
        return {}


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        b = os.path.join(self.d.name, "bin")
        self.jd, self.sd = os.path.join(self.d.name, "jobs.d"), os.path.join(self.d.name, "state")
        for x in (b, self.jd):
            os.mkdir(x)
        self.log = os.path.join(self.d.name, "stub.log")
        with open(os.path.join(b, "systemd-run"), "w") as f:
            f.write(STUB)
        os.chmod(os.path.join(b, "systemd-run"), 0o755)
        self.env = dict(os.environ)
        os.environ["PATH"] = b + ":" + os.environ["PATH"]
        os.environ["STUB_LOG"] = self.log
        self.hub = Hub()

    def tearDown(self):
        os.environ.clear()
        os.environ.update(self.env)
        self.d.cleanup()

    def add(self, name, **manifest):
        p = os.path.join(self.jd, name)
        with open(p, "w") as f:
            f.write("#!/bin/sh\ntouch '%s.ran'\n" % p)
        os.chmod(p, 0o755)
        with open(p + ".json", "w") as f:
            json.dump(manifest, f)
        return p

    def stub_calls(self):
        try:
            with open(self.log) as f:
                return f.read().splitlines()
        except OSError:
            return []

    def test_capped_job_runs_in_scope(self):
        p = self.add("capped", memory_max="600M")
        r = jobs.run_due(self.hub, self.jd, self.sd)
        self.assertEqual(r, {"capped": "ok"})
        self.assertTrue(os.path.exists(p + ".ran"))
        self.assertEqual(self.stub_calls(), ["--scope -q -p MemoryMax=600M -p MemorySwapMax=100M " + p])

    def test_user_clock_adds_user(self):
        p = self.add("capped", memory_max="2G")
        jobs.run_due(self.hub, self.jd, self.sd, user_scope=True)
        self.assertEqual(self.stub_calls(), ["--user --scope -q -p MemoryMax=2G -p MemorySwapMax=100M " + p])

    def test_argv_has_both_caps_in_both_scopes(self):
        j = {"path": "/x/job", "memory_max": "300M"}
        base = ["--scope", "-q", "-p", "MemoryMax=300M", "-p", "MemorySwapMax=100M", "/x/job"]
        self.assertEqual(jobs.job_command(j), ["systemd-run"] + base)
        self.assertEqual(jobs.job_command(j, True), ["systemd-run", "--user"] + base)
        self.assertEqual(jobs.job_command({"path": "/x/job"}), ["/x/job"])

    def test_job_without_memory_max_runs_as_before(self):
        p = self.add("plain", every=1)
        self.assertEqual(jobs.job_command(jobs.list_jobs(self.jd)[0]), [p])
        self.assertEqual(jobs.run_due(self.hub, self.jd, self.sd), {"plain": "ok"})
        self.assertTrue(os.path.exists(p + ".ran"))
        self.assertEqual(self.stub_calls(), [])

    def test_bad_values_are_bad_manifests(self):
        for i, v in enumerate(["0", "-1", "6 00M", "600MB", "abc", "", "1G; reboot"]):
            self.add("bad%d" % i, memory_max=v)
        for j in jobs.list_jobs(self.jd):
            self.assertIn("memory_max", j["error"] or "", j["name"])
        self.assertEqual(self.stub_calls(), [])

    def test_failed_scope_start_is_a_pain(self):
        self.add("capped", memory_max="1M")
        os.chmod(os.path.join(self.d.name, "bin", "systemd-run"), 0o644)
        os.environ["PATH"] = os.path.join(self.d.name, "bin") + ":" + self.env["PATH"]
        r = jobs.run_due(self.hub, self.jd, self.sd)
        self.assertNotEqual(r["capped"], "ok")
        self.assertEqual(len(self.hub.pains), 1)


class Folds(unittest.TestCase):
    def test_each_fold_cap_is_in_its_manifest(self):
        for commit, (job, value) in FOLDS.items():
            if job in FAST:
                with open(os.path.join(ROOT, "modules/clock/user-jobs-fast.d", job)) as f:
                    self.assertIn("MemoryMax=%s " % value, f.read(), "%s (%s)" % (job, commit))
                continue
            with open(os.path.join(ROOT, "modules/clock/user-jobs.d", job + ".json")) as f:
                self.assertEqual(json.load(f).get("memory_max"), value, "%s (%s)" % (job, commit))
            j = [x for x in jobs.list_jobs(os.path.join(ROOT, "modules/clock/user-jobs.d")) if x["name"] == job][0]
            self.assertIsNone(j["error"])
            self.assertEqual(j["memory_max"], value)

    def test_table_matches_the_commits(self):
        """Where git history is present, the commit really removed that MemoryMax line."""
        seen = 0
        for commit, (job, value) in FOLDS.items():
            r = subprocess.run(["git", "-C", ROOT, "show", "--format=", commit], capture_output=True, text=True)
            if r.returncode != 0:
                continue  # shallow clone: the manifest test above still holds
            seen += 1
            self.assertIn("\n-MemoryMax=%s\n" % value, "\n" + r.stdout + "\n", commit)
        print("fold commits checked in history: %d of %d" % (seen, len(FOLDS)), file=sys.stderr)


if __name__ == "__main__":
    unittest.main()
