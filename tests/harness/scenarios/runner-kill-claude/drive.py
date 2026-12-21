"""runner-kill-claude (#1780, exit test 2 variant): only claude is killed,
the runner lives. Expect exit 137 recorded in a run_event, the lease
released with NO wait for expiry (the clock never moves), the task ready."""
import os
import signal
import sys

sys.path.insert(0, os.environ["HARNESS_DIR"])
import runnerlib as L  # noqa: E402

task = L.api("POST", "/tasks", {"title": "claude dies, runner lives"})["id"]
L.set_script([{"block": True}])
L.check("started attempt 1" in L.dispatch("--ttl", "600"), "pass starts attempt 1")
pid = L.run_pid(task)
L.check(L.wait_until(lambda: L.claude_of(task, 1) is not None), "claude is running")
os.kill(L.claude_of(task, 1), signal.SIGKILL)
L.check(L.wait_until(lambda: not L.alive(pid)), "the runner ended by itself")
L.check(L.api("GET", "/tasks/" + task)["state"] == "ready", "the lease was released: task ready")
L.check(len(L.events("lease.expired")) == 0 and len(L.events("lease.released")) == 1,
        "released, not expired: no wait for the TTL")
ev = L.journal(task, "run_event")
L.check(len(ev) == 1 and ev[0]["body"]["exit_code"] == 137, "run_event records exit 137")
L.cleanup()
