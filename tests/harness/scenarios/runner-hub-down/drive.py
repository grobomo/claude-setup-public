"""runner-hub-down (#1780, exit test 2 variant): the hub dies mid-run. The
runner's self-fence (one lease TTL on ITS monotonic clock) kills the run
before any retry could start. Expect no run alive afterwards. The TTL is
2 real seconds here; the fake clock cannot move a monotonic clock."""
import os
import signal
import sys

sys.path.insert(0, os.environ["HARNESS_DIR"])
import runnerlib as L  # noqa: E402

task = L.api("POST", "/tasks", {"title": "hub dies mid-run"})["id"]
L.set_script([{"block": True}])
L.check("started attempt 1" in L.dispatch("--ttl", "2"), "pass starts attempt 1")
pid = L.run_pid(task)
L.check(L.wait_until(lambda: L.claude_of(task, 1) is not None), "claude is running")
os.kill(int(os.environ["STUB_PID"]), signal.SIGKILL)
L.check(L.wait_until(lambda: not L.alive(pid), 20), "the runner ended after the hub went away")
L.check(L.wait_until(lambda: L.claude_of(task, 1) is None, 5), "no claude left alive: the self-fence killed it")
with open(os.path.join(L.STATE, "runs", "%s-1.log" % task)) as f:
    L.check("self-fence" in f.read(), "the runner says why: self-fence")
L.cleanup()
