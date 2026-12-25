"""Tests for modules/runner/run-task and heartbeat.py (#1771).
Run: python3 -I tests/runner/test_run_task.py
Real hub stub on a temp socket, the harness fake claude, no network.
RUN_TASK_PATH points at a mutated copy for a mutation check."""
import importlib.machinery
import importlib.util
import json
import os
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest
os.environ["HUB_AGENT_TOKEN"] = "runner"  # test-mode hub: the token names the agent (#2649)

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
RUNNER = os.path.join(REPO, "modules", "runner")
RUN_TASK = os.environ.get("RUN_TASK_PATH", os.path.join(RUNNER, "run-task"))
STUB = os.path.join(REPO, "modules", "hub", "stub", "hub-stub.py")
FAKE = os.path.join(REPO, "tests", "harness", "fake-claude")
sys.path.insert(0, RUNNER)
import heartbeat  # noqa: E402

ld = importlib.machinery.SourceFileLoader("run_task", RUN_TASK)
rt = importlib.util.module_from_spec(importlib.util.spec_from_loader("run_task", ld))
ld.exec_module(rt)

# a claude that records argv and env, then blocks (BLOCK=1) or plays the fake
WRAP = """#!/bin/bash
if [ "$1" = --version ]; then echo "2.1.332 (Claude Code)"; exit 0; fi
printf '%s\\n' "$@" > "$T/argv"
env > "$T/env"
echo $$ > "$T/claude.pid"
if [ "${BLOCK:-0}" = 1 ]; then exec sleep 30; fi
exec python3 "$FAKE" "$@"
"""


def rd(p):
    with open(p) as f:
        return f.read()


def wr(p, obj):
    with open(p, "w") as f:
        json.dump(obj, f)


class RunTask(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.sock = os.path.join(self.t, "hub.sock")
        clock = os.path.join(self.t, "clock")
        with open(clock, "w") as f:
            f.write("1700000000\n")
        bin_ = os.path.join(self.t, "bin")
        os.mkdir(bin_)
        with open(os.path.join(bin_, "claude"), "w") as f:
            f.write(WRAP)
        os.chmod(os.path.join(bin_, "claude"), 0o755)
        self.roles = os.path.join(self.t, "roles")
        os.mkdir(self.roles)
        role = json.loads(rd(os.path.join(RUNNER, "roles", "builder.json")))
        role.update(scope=False, time_limit_s=20, kill_after_s=2)  # no systemd in a test
        wr(os.path.join(self.roles, "builder.json"), role)
        self.env = dict(os.environ, HUB_CLOCK_FILE=clock, T=self.t, FAKE=FAKE,
                        HARNESS_DIR=os.path.dirname(FAKE), HUB_SOCK=self.sock,
                        PATH=bin_ + os.pathsep + os.environ["PATH"])
        self.stub = subprocess.Popen([sys.executable, STUB, "--socket", self.sock],
                                     env=self.env, stderr=subprocess.DEVNULL)
        for _ in range(100):
            try:
                s = socket.socket(socket.AF_UNIX)
                s.connect(self.sock)
                s.close()
                break
            except OSError:
                time.sleep(0.05)
        st, task = self.hub("POST", "/tasks", {"title": "demo task"})
        self.task = task["id"]
        st, ls = self.hub("POST", "/tasks/%s/claim" % self.task, {"ttl": 900})
        self.lease = ls["id"]

    def tearDown(self):
        self.stub.kill()
        self.stub.wait()
        shutil.rmtree(self.t, ignore_errors=True)

    def hub(self, m, p, b=None):
        return heartbeat.call(self.sock, m, p, b, "runner")

    def run_task(self, steps=None, block=False, ttl=900, every=None, during=None):
        if steps is not None:
            sp = os.path.join(self.t, "steps.json")
            wr(sp, steps)
            self.env["FAKE_CLAUDE_SCRIPT"] = sp
        self.env["BLOCK"] = "1" if block else "0"
        cmd = [sys.executable, RUN_TASK, "--task", self.task, "--lease", self.lease,
               "--role", "builder", "--sock", self.sock, "--roles-dir", self.roles,
               "--run-dir", os.path.join(self.t, "run"), "--ttl", str(ttl)]
        if every:
            cmd += ["--heartbeat-every", str(every)]
        p = subprocess.Popen(cmd, env=self.env, stdout=subprocess.PIPE,
                             stderr=subprocess.PIPE, text=True)
        if during:
            during()
        out, err = p.communicate(timeout=60)
        return p.returncode, out, err

    def wait_pid(self):
        f = os.path.join(self.t, "claude.pid")
        for _ in range(200):
            if os.path.exists(f) and rd(f).strip():
                return int(rd(f))
            time.sleep(0.05)
        self.fail("claude never started")

    def task_state(self):
        return self.hub("GET", "/tasks/" + self.task)[1]["state"]

    def run_events(self):
        _, j = self.hub("GET", "/journal?task=" + self.task)
        return [e["body"] for e in j["entries"] if e["type"] == "run_event"]

    def assert_failed(self, rc, err, why):
        self.assertEqual(rc, 1, err)
        self.assertIn(why, err)
        self.assertEqual(self.task_state(), "ready", "a failure must release, never complete")
        st, _ = self.hub("POST", "/leases/%s/heartbeat" % self.lease, {})
        self.assertEqual(st, 404, "lease still held after a failed run")
        ev = self.run_events()
        self.assertEqual(len(ev), 1)
        self.assertEqual(ev[0]["outcome"], "failed")
        return ev[0]

    def handoff(self, status):
        return [{"say": json.dumps({"status": status, "summary": "did a thing"})}]

    # --- one good run ---
    def test_done_completes_lease(self):
        rc, out, err = self.run_task(self.handoff("done"))
        self.assertEqual(rc, 0, err)
        self.assertEqual(self.task_state(), "done")
        self.assertEqual(self.run_events(), [])
        env = rd(os.path.join(self.t, "env"))
        for k in ("CLAUDE_ROLE=builder", "TASK_ID=" + self.task, "RUN_ID=r-",
                  "HUB_SOCKET=" + self.sock, "RUN_DIR="):
            self.assertIn(k, env)
        brief = rd(os.path.join(self.t, "run", "brief.txt"))
        self.assertTrue(brief.startswith("== TIME BANNER =="))
        self.assertIn("demo task", brief)
        self.assertTrue(os.path.exists(os.path.join(self.t, "run", "bell.json")))

    def test_brief_has_last_handoff_and_state(self):
        for t, b in [("handoff", {"summary": "SUMX"}),
                     ("session_state", {"text": "STATEY"})]:
            self.hub("POST", "/journal", {"task": self.task, "type": t, "body": b})
        self.run_task(self.handoff("continue"))
        b = rd(os.path.join(self.t, "run", "brief.txt"))
        self.assertIn("Handoff: SUMX", b)
        self.assertIn("SESSION_STATE: STATEY", b)

    def test_brief_without_handoff_says_none(self):
        self.run_task(self.handoff("continue"))
        b = rd(os.path.join(self.t, "run", "brief.txt"))
        self.assertIn("Handoff: (none)\nSESSION_STATE: (none)", b)

    def test_continue_releases(self):
        rc, out, err = self.run_task(self.handoff("continue"))
        self.assertEqual(rc, 0, err)
        self.assertEqual(self.task_state(), "ready")

    # --- each failure ends as a failed run ---
    def test_exit_143(self):
        ev = self.assert_failed(*self.run_task([{"die": 143}])[::2], why="exit 143")
        self.assertEqual(ev["exit_code"], 143)

    def test_exit_137(self):
        ev = self.assert_failed(*self.run_task([{"die": 137}])[::2], why="exit 137")
        self.assertEqual(ev["exit_code"], 137)

    def test_real_sigkill_is_137(self):
        def kill():
            os.kill(self.wait_pid(), signal.SIGKILL)
        rc, _, err = self.run_task(block=True, during=kill)
        self.assertEqual(self.assert_failed(rc, err, "exit 137")["exit_code"], 137)

    def test_invalid_handoff(self):
        rc, _, err = self.run_task([{"say": "I am done, trust me"}])
        self.assert_failed(rc, err, "invalid handoff")

    def test_is_error_result(self):
        rc, _, err = self.run_task([{"exit": 1}])
        self.assert_failed(rc, err, "is_error")

    def test_lease_gone_kills_run(self):
        def take():
            self.wait_pid()
            self.hub("POST", "/leases/%s/release" % self.lease, {})
        t0 = time.monotonic()
        rc, _, err = self.run_task(block=True, every=0.2, during=take)
        self.assertLess(time.monotonic() - t0, 15, "run was not stopped")
        self.assertEqual(rc, 1, err)
        self.assertIn("lease gone", err)
        self.assertEqual(self.run_events()[0]["reason"], "lease gone")

    def test_self_fence_when_hub_silent(self):
        pid = []

        def hub_down():
            pid.append(self.wait_pid())
            time.sleep(0.5)  # a few good heartbeats first
            self.stub.kill()
        t0 = time.monotonic()
        rc, _, err = self.run_task(block=True, ttl=2, every=0.2, during=hub_down)
        took = time.monotonic() - t0
        self.assertEqual(rc, 1, err)
        self.assertIn("self-fence", err)
        self.assertLess(took, 15)
        self.assertGreater(took, 2, "fenced before one TTL passed")
        with self.assertRaises(ProcessLookupError):
            os.kill(pid[0], 0)

    def test_no_run_dir_no_run(self):
        os.makedirs(os.path.join(self.t, "run"))  # exists: refuse, never reuse
        rc, _, err = self.run_task(self.handoff("done"))
        self.assertEqual(rc, 2)
        self.assertFalse(os.path.exists(os.path.join(self.t, "argv")))


class Argv(unittest.TestCase):
    """The command each real role file starts (context diet, scope, no --bare)."""

    def test_every_role(self):
        names = [n for n in os.listdir(os.path.join(RUNNER, "roles")) if n.endswith(".json")]
        self.assertTrue(names)
        for n in names:
            role = rt.load_role(os.path.join(RUNNER, "roles"), n[:-5])
            a = rt.build_argv(role, "BRIEF", "/run/settings.json")
            self.assertNotIn("--bare", a, n)
            self.assertEqual(a[:5], ["systemd-run", "--user", "--scope", "--quiet", "-p"], n)
            self.assertIn("MemoryMax=" + role["memory_max"], a)
            self.assertIn("TasksMax=%d" % role["tasks_max"], a)
            i = a.index("timeout")
            self.assertEqual(a[i + 1:i + 4], ["--kill-after=%d" % role["kill_after_s"],
                                             str(role["time_limit_s"]), "claude"])
            c = a[i + 3:]
            self.assertEqual(c[:3], ["claude", "-p", "BRIEF"])
            for flag in ("--disable-slash-commands", "--strict-mcp-config", "--json-schema"):
                self.assertIn(flag, c, n)
            self.assertEqual(c[c.index("--output-format") + 1], "json")
            self.assertEqual(c[c.index("--tools") + 1], ",".join(role["diet"]["tools"]))
            self.assertEqual(c[c.index("--mcp-config") + 1], '{"mcpServers":{}}')
            self.assertEqual(c[c.index("--settings") + 1], "/run/settings.json")
            self.assertEqual(role["settings"].get("enabledPlugins"), {}, n)
            for k in role["unmeasured"]:
                self.assertIn(k, role, n)
            for k in ("memory_max", "tasks_max"):
                self.assertIn(k, role["unmeasured"], "%s: %s not marked" % (n, k))

    def test_parse_handoff(self):
        ok = json.dumps({"is_error": False, "structured_output": {"status": "done", "summary": "s"}})
        self.assertEqual(rt.parse_handoff(ok)[0]["status"], "done")
        bad = json.dumps({"is_error": False, "structured_output": {"status": "maybe", "summary": "s"}})
        self.assertIsNone(rt.parse_handoff(bad)[0])
        self.assertIsNone(rt.parse_handoff("")[0])


if __name__ == "__main__":
    unittest.main(verbosity=1)
