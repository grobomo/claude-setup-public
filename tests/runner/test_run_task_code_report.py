"""run-task runs a code-only reporter task with no model (MR, #3306, part of #1728).
Run: python3 -I tests/runner/test_run_task_code_report.py
A throwaway repo copy holds run-task, a report list and fake tools/. Fake
claude and sudo leave marker files. RUN_TASK_PATH: mutated run-task copy."""
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import unittest
os.environ["HUB_AGENT_TOKEN"] = "runner"

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
RUNNER = os.path.join(REPO, "modules", "runner")
RUN_TASK = os.environ.get("RUN_TASK_PATH", os.path.join(RUNNER, "run-task"))
STUB = os.path.join(REPO, "modules", "hub", "stub", "hub-stub.py")
sys.path.insert(0, RUNNER)
import heartbeat  # noqa: E402

MARK = '#!/bin/bash\nif [ "$1" = --version ]; then echo "2.1.332"; exit 0; fi\ntouch "$T/%s.marker"\nexit 0\n'
GOOD = '#!/bin/bash\ntouch "$T/good.ran"\npwd > "$T/good.cwd"\nexit 0\n'
FAIL = '#!/bin/bash\necho boom-msg >&2\nexit 3\n'
REPORTS = {"reports": [
    {"name": "good", "kind": "code", "ref": "tools/good"},
    {"name": "failing", "kind": "code", "ref": "tools/failing"},
    {"name": "linked", "kind": "code", "ref": "tools/linked"},
    {"name": "outside", "kind": "code", "ref": "../outside"},
    {"name": "llmone", "kind": "llm", "ref": "tools/good"}]}


def put(path, text, mode=0o755):
    with open(path, "w") as f:
        f.write(text)
    os.chmod(path, mode)


class CodeReport(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)
        t = self.t
        self.root = os.path.join(t, "repo")
        rr = os.path.join(self.root, "modules", "runner")
        shutil.copytree(RUNNER, rr, ignore=shutil.ignore_patterns("__pycache__"))
        shutil.copyfile(RUN_TASK, os.path.join(rr, "run-task"))
        shutil.copytree(os.path.join(REPO, "modules", "hub"), os.path.join(self.root, "modules", "hub"),
                        ignore=shutil.ignore_patterns("__pycache__"))
        os.makedirs(os.path.join(self.root, "modules", "phase5"))
        os.makedirs(os.path.join(self.root, "tools"))
        with open(os.path.join(self.root, "modules", "phase5", "report-tasks.json"), "w") as f:
            json.dump(REPORTS, f)
        tl = os.path.join(self.root, "tools")
        put(os.path.join(tl, "good"), GOOD)
        put(os.path.join(tl, "failing"), FAIL)
        put(os.path.join(t, "outside"), GOOD.replace("good.ran", "outside.ran"))
        put(os.path.join(self.root, "evil"), GOOD.replace("good.ran", "evil.ran"))
        os.symlink(os.path.join(t, "outside"), os.path.join(tl, "linked"))
        bin_ = os.path.join(t, "bin")
        os.mkdir(bin_)
        put(os.path.join(bin_, "claude"), MARK % "claude")
        put(os.path.join(bin_, "sudo"), MARK % "sudo")
        self.sock = os.path.join(t, "hub.sock")
        clock = os.path.join(t, "clock")
        put(clock, "1700000000\n", 0o644)
        self.env = dict(os.environ, T=t, HUB_CLOCK_FILE=clock, HUB_SOCK=self.sock,
                        PATH=bin_ + os.pathsep + os.environ["PATH"])
        self.stub = subprocess.Popen([sys.executable, STUB, "--socket", self.sock],
                                     env=self.env, stderr=subprocess.DEVNULL)
        self.addCleanup(lambda: (self.stub.kill(), self.stub.wait()))
        for _ in range(100):
            try:
                s = socket.socket(socket.AF_UNIX)
                s.connect(self.sock)
                s.close()
                break
            except OSError:
                time.sleep(0.05)

    def hub(self, m, p, b=None):
        return heartbeat.call(self.sock, m, p, b, "runner")

    def run_report(self, payload, account=None, role="reporter"):
        _, task = self.hub("POST", "/tasks", {"title": "report", "payload": payload})
        tid = task["id"]
        _, ls = self.hub("POST", "/tasks/%s/claim" % tid, {"ttl": 900})
        cmd = [sys.executable, os.path.join(self.root, "modules", "runner", "run-task"),
               "--task", tid, "--lease", ls["id"], "--role", role, "--sock", self.sock,
               "--run-dir", os.path.join(self.t, "run-" + tid), "--ttl", "900"]
        if account:
            cmd += ["--account", account]
        p = subprocess.run(cmd, env=self.env, capture_output=True, text=True, timeout=60)
        _, j = self.hub("GET", "/journal?task=" + tid)
        self.tid, self.lease = tid, ls["id"]
        return p, j["entries"]

    def marker(self, name):
        return os.path.exists(os.path.join(self.t, name))

    def state(self):
        return self.hub("GET", "/tasks/" + self.tid)[1]["state"]

    def lease_gone(self):
        return self.hub("POST", "/leases/%s/heartbeat" % self.lease, {})[0] == 404

    def test_code_entry_runs_and_completes(self):
        p, _ = self.run_report({"name": "good", "kind": "code"})
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertTrue(self.marker("good.ran"))
        self.assertFalse(self.marker("claude.marker"))
        self.assertFalse(self.marker("sudo.marker"))
        self.assertEqual(self.state(), "done")
        with open(os.path.join(self.t, "good.cwd")) as f:
            self.assertEqual(f.read().strip(), os.path.realpath(self.root))

    def test_payload_ref_ignored(self):
        p, _ = self.run_report({"name": "good", "kind": "code", "ref": "evil"})
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertTrue(self.marker("good.ran"))
        self.assertFalse(self.marker("evil.ran"))

    def test_symlink_and_outside_refuse(self):
        for name, ran in (("linked", "outside.ran"), ("outside", "outside.ran")):
            p, ev = self.run_report({"name": name})
            self.assertEqual(p.returncode, 2, p.stderr)
            self.assertFalse(self.marker(ran))
            self.assertIn("bad ref", p.stderr)
            self.assertEqual(self.state(), "ready")

    def test_unknown_name_exit_2(self):
        p, ev = self.run_report({"name": "nope"})
        self.assertEqual(p.returncode, 2, p.stderr)
        self.assertFalse(self.marker("good.ran"))
        self.assertEqual([e["body"]["outcome"] for e in ev if e["type"] == "run_event"],
                         ["not started"])
        self.assertEqual(self.state(), "ready")
        self.assertTrue(self.lease_gone())

    def test_exit_3_blocks(self):
        p, ev = self.run_report({"name": "failing"})
        self.assertNotEqual(p.returncode, 0)
        self.assertIn("exit 3", p.stderr)
        h = [e["body"] for e in ev if e["type"] == "handoff"]
        self.assertEqual(h[0]["status"], "blocked")
        self.assertIn("exit 3", h[0]["summary"])
        self.assertIn("boom-msg", h[0]["summary"])
        self.assertEqual(self.state(), "ready")
        self.assertTrue(self.lease_gone())

    def test_account_ignored_no_sudo(self):
        p, _ = self.run_report({"name": "good"}, account="claude3")
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertFalse(self.marker("sudo.marker"))
        self.assertIn("ignored", p.stderr)

    def test_llm_kind_keeps_claude(self):
        self.run_report({"name": "llmone"})
        self.assertTrue(self.marker("claude.marker"))
        self.assertFalse(self.marker("good.ran"))


if __name__ == "__main__":
    unittest.main()
