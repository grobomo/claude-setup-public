"""Tests for modules/runner/outcome.py (#1776).
Run: python3 -I tests/runner/test_outcome.py
Real hub stub on a temp socket; run-task end to end with the fake claude.
Mutation checks: tools/run-mutation (copies the tree)."""
import importlib.machinery
import importlib.util
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import unittest
os.environ["HUB_AGENT_TOKEN"] = "runner"  # test-mode hub: the token names the agent (#2649)

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
RUNNER = os.path.join(REPO, "modules", "runner")
STUB = os.path.join(REPO, "modules", "hub", "stub", "hub-stub.py")
FAKE = os.path.join(REPO, "tests", "harness", "fake-claude")
sys.path.insert(0, RUNNER)
import heartbeat  # noqa: E402

SRC = os.path.join(RUNNER, "outcome.py")
ld = importlib.machinery.SourceFileLoader("outcome_t", SRC)
oc = importlib.util.module_from_spec(importlib.util.spec_from_loader("outcome_t", ld))
ld.exec_module(oc)
oc.WSS = os.path.join(REPO, "modules", "claude", "continuous-work", "write-session-state.py")


class Outcome(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.sock = os.path.join(self.t, "hub.sock")
        clock = os.path.join(self.t, "clock")
        with open(clock, "w") as f:
            f.write("1700000000\n")
        self.env = dict(os.environ, HUB_CLOCK_FILE=clock)
        self.stub = subprocess.Popen([sys.executable, STUB, "--socket", self.sock],
                                     env=self.env, stderr=subprocess.DEVNULL)
        for _ in range(100):
            try:
                s = socket.socket(socket.AF_UNIX)
                s.connect(self.sock)
                s.close()
                break
            except OSError:
                s.close()
                import time
                time.sleep(0.05)
        _, task = self.hub("POST", "/tasks", {"title": "demo"})
        self.task = task["id"]
        _, ls = self.hub("POST", "/tasks/%s/claim" % self.task, {"ttl": 900})
        self.lease = ls["id"]

    def tearDown(self):
        self.stub.kill()
        self.stub.wait()
        shutil.rmtree(self.t, ignore_errors=True)

    def hub(self, m, p, b=None):
        return heartbeat.call(self.sock, m, p, b, "runner")

    def entries(self, typ):
        _, j = self.hub("GET", "/journal?task=" + self.task)
        return [e["body"] for e in j["entries"] if e["type"] == typ]

    def state(self):
        return self.hub("GET", "/tasks/" + self.task)[1]["state"]

    def finish(self, handoff, role=None):
        return oc.finish(self.hub, role or {}, self.task, self.lease, "r-1", handoff)

    def test_handoff_is_journal_entry(self):
        self.assertEqual(self.finish({"status": "continue", "summary": "half"}), (0, "continue"))
        h = self.entries("handoff")
        self.assertEqual(len(h), 1)
        self.assertEqual((h[0]["status"], h[0]["summary"], h[0]["run_id"]),
                         ("continue", "half", "r-1"))
        self.assertEqual(self.state(), "ready")

    def test_done_completes(self):
        self.assertEqual(self.finish({"status": "done", "summary": "s"}), (0, "done"))
        self.assertEqual(self.state(), "done")

    def test_pain_and_questions(self):
        self.finish({"status": "blocked", "summary": "s", "pain": "tests flaky",
                     "questions": ["Which port?", "Ship it?"]})
        _, cases = self.hub("GET", "/cases")
        self.assertEqual([c["text"] for c in cases["cases"]], ["tests flaky"])
        self.assertEqual(cases["cases"][0]["task_id"], self.task)
        _, m = self.hub("GET", "/messages?to=user")
        bodies = [x["body"] for x in m["messages"]]
        self.assertEqual(len(bodies), 2)
        self.assertIn("Which port?", bodies[0])
        self.assertEqual(self.state(), "ready")

    def test_no_pain_no_call(self):
        self.finish({"status": "continue", "summary": "s"})
        self.assertEqual(self.hub("GET", "/cases")[1]["cases"], [])
        self.assertEqual(self.hub("GET", "/messages?to=user")[1]["messages"], [])

    def test_failing_done_check_becomes_continue(self):
        role = {"done_check": ["sh", "-c", 'echo "PR for $TASK_ID not merged"; exit 1']}
        self.assertEqual(self.finish({"status": "done", "summary": "s"}, role), (0, "continue"))
        h = self.entries("handoff")[0]
        self.assertEqual((h["status"], h["model_status"]), ("continue", "done"))
        self.assertFalse(h["done_check"]["ok"])
        self.assertIn("PR for %s not merged" % self.task, h["done_check"]["output"])
        self.assertEqual(self.state(), "ready", "a failed check must not complete")

    def test_passing_done_check_completes(self):
        self.assertEqual(self.finish({"status": "done", "summary": "s"},
                                     {"done_check": ["true"]}), (0, "done"))
        self.assertTrue(self.entries("handoff")[0]["done_check"]["ok"])
        self.assertEqual(self.state(), "done")

    def test_check_that_cannot_run_is_failure(self):
        rc, st = self.finish({"status": "done", "summary": "s"},
                             {"done_check": [os.path.join(self.t, "nope")]})
        self.assertEqual(st, "continue")

    def test_journal_refused_releases_never_completes(self):
        calls = []

        def hub(m, p, b=None):
            calls.append((m, p))
            if p == "/journal":
                return 500, {}
            return self.hub(m, p, b)
        rc, _ = oc.finish(hub, {}, self.task, self.lease, "r-1", {"status": "done", "summary": "s"})
        self.assertEqual(rc, 1)
        self.assertEqual(self.state(), "ready")
        self.assertNotIn(("POST", "/leases/%s/complete" % self.lease), calls)

    def test_missing_transcript_noted(self):
        b = oc.session_state(self.hub, self.task, "r-1", "abc-123", self.t)
        self.assertIn("no transcript", b["note"])
        self.assertEqual(len(self.entries("session_state")), 1)
        self.assertIn("no transcript", oc.session_state(self.hub, self.task, "r-1", None)["note"])
        self.assertIsNone(oc.find_transcript("../../etc/x", self.t))

    def test_transcript_becomes_session_state(self):
        d = os.path.join(self.t, "-proj")
        os.mkdir(d)
        with open(os.path.join(d, "abc-123.jsonl"), "w") as f:
            f.write(json.dumps({"type": "user", "message": {"role": "user",
                                "content": "please fix the widget"}}) + "\n")
        b = oc.session_state(self.hub, self.task, "r-1", "abc-123", self.t)
        self.assertNotIn("note", b, b)
        self.assertIn("please fix the widget", self.entries("session_state")[0]["text"])


class EndToEnd(unittest.TestCase):
    """run-task with the fake claude: the handoff lands in the journal."""

    def test_run_task_writes_handoff(self):
        t = tempfile.mkdtemp()
        try:
            sock = os.path.join(t, "hub.sock")
            clock = os.path.join(t, "clock")
            with open(clock, "w") as f:
                f.write("1700000000\n")
            bin_ = os.path.join(t, "bin")
            os.mkdir(bin_)
            with open(os.path.join(bin_, "claude"), "w") as f:
                f.write('#!/bin/bash\nexec python3 "%s" "$@"\n' % FAKE)
            os.chmod(os.path.join(bin_, "claude"), 0o755)
            roles = os.path.join(t, "roles")
            os.mkdir(roles)
            with open(os.path.join(RUNNER, "roles", "builder.json")) as f:
                role = json.load(f)
            role.update(scope=False, time_limit_s=20, kill_after_s=2, done_check=["false"])
            with open(os.path.join(roles, "builder.json"), "w") as f:
                json.dump(role, f)
            steps = os.path.join(t, "steps.json")
            with open(steps, "w") as f:
                json.dump([{"say": json.dumps({"status": "done", "summary": "x",
                                               "questions": ["ok?"]})}], f)
            env = dict(os.environ, HUB_CLOCK_FILE=clock, HUB_SOCK=sock,
                       FAKE_CLAUDE_SCRIPT=steps, HARNESS_DIR=os.path.dirname(FAKE),
                       RUNNER_PROJECTS_DIR=t, PATH=bin_ + os.pathsep + os.environ["PATH"])
            stub = subprocess.Popen([sys.executable, STUB, "--socket", sock], env=env,
                                    stderr=subprocess.DEVNULL)
            try:
                import time
                for _ in range(100):
                    if os.path.exists(sock):
                        break
                    time.sleep(0.05)
                time.sleep(0.1)

                def hub(m, p, b=None):
                    return heartbeat.call(sock, m, p, b, "runner")
                _, task = hub("POST", "/tasks", {"title": "e2e"})
                _, ls = hub("POST", "/tasks/%s/claim" % task["id"], {"ttl": 900})
                p = subprocess.run([sys.executable, os.path.join(RUNNER, "run-task"),
                                    "--task", task["id"], "--lease", ls["id"], "--role",
                                    "builder", "--sock", sock, "--roles-dir", roles,
                                    "--run-dir", os.path.join(t, "run")],
                                   env=env, capture_output=True, text=True, timeout=60)
                self.assertEqual(p.returncode, 0, p.stderr)
                self.assertEqual(json.loads(p.stdout)["status"], "continue")
                _, j = hub("GET", "/journal?task=" + task["id"])
                types = [e["type"] for e in j["entries"]]
                self.assertEqual(sorted(types), ["handoff", "session_state"])
                self.assertEqual(hub("GET", "/tasks/" + task["id"])[1]["state"], "ready")
                self.assertEqual(len(hub("GET", "/messages?to=user")[1]["messages"]), 1)
            finally:
                stub.kill()
                stub.wait()
        finally:
            shutil.rmtree(t, ignore_errors=True)


if __name__ == "__main__":
    unittest.main(verbosity=1)
