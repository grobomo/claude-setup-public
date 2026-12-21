"""no-long-claude (#1848, exit test X3): a day of fake ticks, one run each
(48 ticks of 30 min on the fake clock). Expect: every run ends before the
30 min run cap (fake time), and no claude process exists between runs or
at the end. Mutation: a fake claude that never ends (the Stop-hook loop
stand-in) fails the "run ended" check."""
import json
import os
import sys

sys.path.insert(0, os.environ["HARNESS_DIR"])
import runnerlib as L  # noqa: E402

CAP_S = 30 * 60
TICKS = 48


def now():
    with open(os.environ["HUB_CLOCK_FILE"]) as f:
        return int(f.read())


def claudes():
    return [p for p, _ in L.procs(L.TMP)]


for tick in range(TICKS):
    task = L.api("POST", "/tasks", {"title": "tick %d" % tick})["id"]
    L.set_script([{"say": json.dumps({"status": "done", "summary": "tick %d" % tick})}])
    start = now()
    L.dispatch()
    pid = L.run_pid(task)
    L.check(L.wait_until(lambda: not L.alive(pid)), "tick %d: run ended" % tick)
    L.check(now() - start <= CAP_S, "tick %d: run within the 30 min cap" % tick)
    L.check(not claudes(), "tick %d: no claude between runs" % tick)
    L.advance(CAP_S)
L.check(not claudes(), "no claude at the end of the day")
L.cleanup()
