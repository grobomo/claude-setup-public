"""runner-kill-9 (#1780, exit test 2): kill -9 on the whole scope (runner
and claude). The clock passes the lease TTL; the next hub call (the
dispatcher's task list) expires the lease. Attempts 2 and 3 start with the
failure in the brief. After attempt 3 dies too the dispatcher raises pain
`run.died` once, and the stand-in receiver's spool shows it once."""
import os
import signal
import subprocess
import sys

sys.path.insert(0, os.environ["HARNESS_DIR"])
import runnerlib as L  # noqa: E402

TTL = 600
task = L.api("POST", "/tasks", {"title": "dies every time"})["id"]
L.set_script([{"block": True}])


def start(n):
    out = L.dispatch("--ttl", str(TTL))
    L.check("started attempt %d" % n in out, "the pass starts attempt %d" % n)
    L.check(L.wait_until(lambda: L.claude_of(task, n) is not None), "claude %d is running" % n)
    return L.run_pid(task)


def kill9_and_wait(pid, n):
    # the whole scope (what systemd does): the runner's group and claude's own group
    cg = os.getpgid(L.claude_of(task, n))
    os.killpg(pid, signal.SIGKILL)
    os.killpg(cg, signal.SIGKILL)
    L.check(L.wait_until(lambda: L.claude_of(task, n) is None), "scope %d is dead" % n)
    L.check(len(L.events("lease.expired")) == n - 1, "the kill alone expires nothing")
    L.advance(TTL + 100)


for n in (1, 2, 3):
    pid = start(n)
    L.check(len(L.events("lease.expired")) == n - 1, "call of pass %d: lease.expired so far = %d" % (n, n - 1))
    kill9_and_wait(pid, n)
    if n > 1:
        with open(os.path.join(L.STATE, "runs", "%s-%d" % (task, n), "brief.txt")) as f:
            L.check("no handoff" in f.read(), "the brief of attempt %d holds the failure" % n)

out = L.dispatch("--ttl", str(TTL))
L.check("gave up" in out, "after 3 dead attempts the pass gives up")
L.check(len(L.events("lease.expired")) == 3, "one lease.expired per dead lease, none extra")
d = L.journal(task, "dispatch")
L.check([e["body"]["attempt"] for e in d] == [1, 2, 3], "attempts recorded 1, 2, 3 (no fourth)")
L.dispatch("--ttl", str(TTL))
cases = [c for c in L.api("GET", "/cases")["cases"] if c["kind"] == "run.died"]
L.check(len(cases) == 1 and cases[0]["signal_count"] == 1, "one run.died case, raised once")

spool = os.path.join(L.TMP, "pain.spool")
r = subprocess.run([sys.executable, "-I", os.path.join(L.RUNNER, "pain-standin"),
                    "--sock", os.environ["HUB_SOCK"], "--spool", spool, "--after", "0", "--once"],
                   capture_output=True, text=True, timeout=30)
L.check(r.returncode == 0, "the stand-in receiver exits 0")
with open(spool) as f:
    lines = f.read().splitlines()
L.check(len(lines) == 1 and "run.died" in lines[0] and task in lines[0], "the spool shows run.died once")
L.cleanup()
