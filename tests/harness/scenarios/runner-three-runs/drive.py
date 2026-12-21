"""runner-three-runs (#1780, exit test 1): one task, three runs, finished
through the journal and handoffs. Run 1 and 2 hand off `continue`, run 3
`done`. Expect: attempt stays 1, the brief of run N holds the summary of run
N-1, the task ends done with no lease, and the runs never overlapped."""
import json
import os
import sys

sys.path.insert(0, os.path.join(os.environ["HARNESS_DIR"]))
import runnerlib as L  # noqa: E402

task = L.api("POST", "/tasks", {"title": "needs three runs"})["id"]
summaries = ["run one found the file", "run two wrote the fix", "run three merged it"]
for i, s in enumerate(summaries):
    L.set_script([{"say": json.dumps({"status": "done" if i == 2 else "continue", "summary": s})}])
    out = L.dispatch()
    L.check("started attempt 1" in out, "pass %d starts attempt 1" % (i + 1))
    pid = L.run_pid(task)
    L.check(L.wait_until(lambda: not L.alive(pid)), "run %d ended" % (i + 1))
    st = L.api("GET", "/tasks/" + task)["state"]
    L.check(st == ("done" if i == 2 else "ready"), "after run %d the task is %s" % (i + 1, st))
L.check("started" not in L.dispatch(), "a fourth pass finds nothing to run")

j = L.journal(task, "dispatch", "handoff")
L.check([e["type"] for e in j] == ["dispatch", "handoff"] * 3, "journal: dispatch, handoff, three times")
L.check([e["body"]["attempt"] for e in j if e["type"] == "dispatch"] == [1, 1, 1], "attempt stays 1")
L.check([e["body"]["summary"] for e in j if e["type"] == "handoff"] == summaries, "three handoffs kept")
for n in (2, 3):
    with open(os.path.join(L.STATE, "runs", "%s-%d" % (task, n), "brief.txt")) as f:
        brief = f.read()
    L.check(summaries[n - 2] in brief, "brief of run %d holds the summary of run %d" % (n, n - 1))
ev = [e["type"] for e in L.api("GET", "/events?after=0")["events"]
      if e["type"] in ("task.claimed", "lease.released", "task.completed")]
L.check(ev == ["task.claimed", "lease.released"] * 2 + ["task.claimed", "task.completed"],
        "claims and ends alternate: no run overlapped another")
L.check("lease_id" not in L.api("GET", "/tasks/" + task), "the lease is released")
L.cleanup()
