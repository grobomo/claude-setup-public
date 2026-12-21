"""Tests for tools/merge_batch_sweep.py (#1496): fake runner, temp state dir.
Run: python3 -I tests/test_merge_batch_sweep.py"""
import json
import os
import sys
import tempfile
import contextlib
import atexit
import shutil

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools"))
import merge_batch_sweep  # noqa: E402


class Ctx:
    def __init__(self, prs, red=(), stop=False):
        self.state_dir = tempfile.mkdtemp()
        atexit.register(shutil.rmtree, self.state_dir, True)
        self.dry, self.gh, self.repo = False, "gh", "o/r"
        self.build_cmd, self.hand_cmd = "build", "hand"
        self.open_prs = {str(n): {} for n in prs}
        self.red, self.sent, self.merged_list = set(red), [], []
        self.ci_runs, self.logs, self.base, self.nb = 0, [], 0, 0
        self.groups = {}
        self.busy = False
        if stop:
            os.makedirs(self.state_dir + "/merge-batch")
            open(self.state_dir + "/merge-batch/STOP", "w").close()

    def log(self, m): self.logs.append(m)
    def main(self): return f"m{self.base}"

    @contextlib.contextmanager
    def hold(self):
        yield not self.busy

    def call(self, cmd, *a):
        a = [str(x) for x in a]
        if cmd == "build":
            nums = [int(x) for x in a[a.index("--max") + 2:]]
            self.nb += 1
            tok = f"{self.state_dir}/tok{self.nb}.json"
            json.dump({"base": self.main(), "pr": 100 + self.nb,
                       "prs": [{"n": n} for n in nums]}, open(tok, "w"))
            self.groups[100 + self.nb] = nums
            return 0, f"batch: x\n{tok}\n"
        if cmd == "hand":
            self.base += 1
            self.merged_list.append(int(a[0]))
            self.open_prs.pop(a[0], None)
            tok = json.load(open(a[2]))
            assert int(a[0]) in [p["n"] for p in tok["prs"]]
            return 0, ""
        if cmd == "gh" and a[0] == "api":  # draft files (#1529)
            return 0, "tools/a.py\nwiki/x.md\n"
        return 0, ""  # gh pr close

    pend = False
    ov = False

    def overlap(self, old, new, files):
        self.ov_args = (old, new, set(files))
        return self.ov

    def ci(self, n):
        self.ci_runs += 1
        if self.pend:
            return "pending"
        return "red" if self.red & set(self.groups[n]) else "green"

    def merged(self, n): pass
    def send_back(self, n, t): self.sent.append(n)


def drive(c, cands, ticks=30):
    for _ in range(ticks):
        left = [n for n in cands if str(n) in c.open_prs and n not in c.sent]
        if not merge_batch_sweep.tick(c, left) and not os.path.exists(
                c.state_dir + "/merge-batch/bisect.json"):
            break


def check(name, ok):
    print(("ok   " if ok else "FAIL ") + name)
    return ok


r = []
c = Ctx([1, 2, 3])
drive(c, [1, 2, 3])
r.append(check("3 green: one batch, 3 merges in order",
               c.nb == 1 and c.merged_list == [1, 2, 3] and c.ci_runs == 1))

c = Ctx([1, 2, 3, 4], red={4})
drive(c, [1, 2, 3, 4])
r.append(check("4 with one red: 3 merged, 1 sent back, 5 CI runs",
               c.merged_list == [1, 2, 3] and c.sent == [4] and c.ci_runs == 5))

c = Ctx([1, 2, 3], stop=True)
drive(c, [1, 2, 3])
r.append(check("STOP file (#1716): not read, batch runs, no STOP log",
               c.nb == 1 and c.merged_list == [1, 2, 3]
               and not any("STOP" in m for m in c.logs)))

c = Ctx([1])
res = merge_batch_sweep.tick(c, [1])
r.append(check("one PR: slot path, nothing taken",
               res == set() and c.nb == 0))

c = Ctx([1, 2, 3])
c.busy = True
res = merge_batch_sweep.tick(c, [1, 2, 3])
r.append(check("merge lock busy: no build", c.nb == 0 and not c.merged_list))

c = Ctx([1, 2, 3, 4], red={1, 2, 3, 4})
drive(c, [1, 2, 3, 4])
r.append(check("all red: gives up or sends back, nothing merged, no state",
               not c.merged_list and not os.path.exists(
                   c.state_dir + "/merge-batch/bisect.json")))
# #1529: main moved while the batch exists.
def moved(ov, pend):
    c = Ctx([1, 2])
    merge_batch_sweep.tick(c, [1, 2])  # builds draft 101
    c.base, c.ov, c.pend = 1, ov, pend
    merge_batch_sweep.tick(c, [1, 2])
    return c


c = moved(False, True)
r.append(check("moved+disjoint+pending: keep the draft, no rebuild",
               c.nb == 1 and any("wait" in m for m in c.logs)
               and c.ov_args == ("m0", "m1", {"tools/a.py", "wiki/x.md"})))
c.pend = False
merge_batch_sweep.tick(c, [1, 2])
r.append(check("moved+disjoint, then green: rebuilt, same members",
               c.nb == 2 and c.groups[102] == [1, 2] and not c.merged_list))
for ov in (True, None):
    c = moved(ov, True)
    r.append(check(f"moved+overlap={ov}+pending: rebuilt", c.nb == 2))
c = moved(False, False)
r.append(check("moved+green: rebuilt (tree gate unchanged)", c.nb == 2))
c = moved(False, True)
c.base = 0  # not moved
c.call = lambda *a: (_ for _ in ()).throw(AssertionError("no call"))
merge_batch_sweep.tick(c, [1, 2])
r.append(check("not moved+pending: just waits", c.nb == 1))

# Real merge lock: the merge call must find the lock free (#1496).
import merge_lock  # noqa: E402


class LockCtx(Ctx):
    locked_in_merge = None

    @contextlib.contextmanager
    def hold(self):
        with merge_lock.hold(0) as h:
            yield h

    def call(self, cmd, *a):
        if cmd == "hand":
            with merge_lock.hold(0) as h:  # what hand-merge-pr does
                if not h:
                    self.locked_in_merge = True
                    return 1, "lock busy"
        return super().call(cmd, *a)


os.environ["XDG_STATE_HOME"] = tempfile.mkdtemp()
atexit.register(shutil.rmtree, os.environ["XDG_STATE_HOME"], True)
c = LockCtx([1, 2, 3])
drive(c, [1, 2, 3])
r.append(check("real lock: child merge gets the lock",
               c.merged_list == [1, 2, 3] and not c.locked_in_merge))

# #1496 review: TrainCtx.send_back ends with the marker route-prs keys
# on and removes the PR's review .ok files.
from importlib.machinery import SourceFileLoader  # noqa: E402
rd = tempfile.mkdtemp()
os.environ["REVIEW_DIR"] = rd
atexit.register(shutil.rmtree, rd, True)
rmg = SourceFileLoader("rmg", os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "..", "tools",
    "route-merge-green-prs")).load_module()
for n in ("7-aaaaaaaaaaaa", "7-bbbbbbbbbbbb", "70-cccccccccccc"):
    open(os.path.join(rd, f"pr-{n}.ok"), "w").close()
said = []
sw = type("SW", (), {"dry": False, "repo": "o/r", "gh": "gh", "sec": "sec",
                     "seen": {}, "hand_merge": "h", "open_prs": {"7": {}}})()
rmg.call = lambda *a: said.append(a) or (0, "")
rmg.TrainCtx(sw).send_back(7, "red")
body = said[0][-1]
r.append(check("send_back: marker is the last line",
               body.splitlines()[-1] == "<!-- manager: changes -->"))
r.append(check("send_back: pr-7 .ok removed, pr-70 kept",
               os.listdir(rd) == ["pr-70-cccccccccccc.ok"]))

# #1529: TrainCtx.overlap reads the GitHub compare.
def ovl(out, rc=0):
    rmg.call = lambda *a: (rc, out)
    return rmg.TrainCtx(sw).overlap("a", "b", {"x.py"})


r.append(check("TrainCtx.overlap: True/False/None",
               ovl("x.py\ny\n") is True and ovl("y\n") is False
               and ovl("y\n", 1) is None and ovl("") is None
               and ovl(" ".join("f%d" % i for i in range(300))) is None))

# #1511: a failed build names itself in the log (last stderr line).
tc = rmg.TrainCtx(sw)
tc.build_cmd = "sh -c 'echo fatal: not a git repository >&2; exit 1' x"
logs = []
tc.log = logs.append
merge_batch_sweep._build(tc, {"queue": [[1]], "depth": [0]})
r.append(check("build failure logs its stderr",
               any("not a git repository" in m for m in logs)))

# #1590 single merger: a build writes the hold-all PRIORITY; it stays
# while the batch waits, and goes when the batch lands or fails.
import time  # noqa: E402
import merge_priority  # noqa: E402

c = Ctx([1, 2])
merge_batch_sweep.tick(c, [1, 2])  # build
p = merge_priority.read(c.state_dir)
r.append(check("build writes the hold-all PRIORITY",
               p and p["prs"] == [1, 2] and p["files"] == ["*"]))
r.append(check("hold-all: a serial PR waits, no file lookup",
               "in flight" in (merge_priority.waits_for(
                   c.state_dir, 9, lambda: 1 / 0) or "")))
r.append(check("hold-all: a batch member is never held",
               merge_priority.waits_for(c.state_dir, 1, lambda: None) is None))
c.pend = True
merge_batch_sweep.tick(c, [1, 2])
r.append(check("CI pending: hold stays", merge_priority.read(c.state_dir)))
c.pend = False
merge_batch_sweep.tick(c, [1, 2])  # green: merges
r.append(check("batch merged: hold removed",
               c.merged_list == [1, 2] and merge_priority.read(c.state_dir) is None))
c = Ctx([1, 2])
c.red = {1, 2}
drive(c, [1, 2])
r.append(check("batch failed: hold removed",
               merge_priority.read(c.state_dir) is None))
# a refused merge logs why (#1590, second cause of #1587 refusals)
c = Ctx([1, 2])
merge_batch_sweep.tick(c, [1, 2])
def _hand_refuses(cmd, *a):  # like TrainCtx.call: sets last_err itself
    if cmd == "hand":
        c.last_err = "not merged: batch CI still running (unit)"
        return 1, ""
    return 0, ""
c.call = _hand_refuses
merge_batch_sweep.tick(c, [1, 2])
r.append(check("refusal log names the cause",
               any("refused (rc 1)" in m and "batch CI still running" in m
                   for m in c.logs)))
# older than 45 min: ignored and removed
c = Ctx([1, 2])
merge_priority.write(c.state_dir, [1, 2], ["f"], now=time.time() - 46 * 60)
r.append(check("PRIORITY 46 min old: ignored and removed",
               merge_priority.waits_for(c.state_dir, 9, lambda: {"f"}) is None
               and not os.path.exists(c.state_dir + "/merge-batch/PRIORITY")))
merge_priority.write(c.state_dir, [1, 2], ["f"], now=time.time() - 44 * 60)
r.append(check("PRIORITY 44 min old: holds an overlapping PR",
               "waits for batch [1, 2]" in (merge_priority.waits_for(
                   c.state_dir, 9, lambda: {"f", "g"}) or "")))
r.append(check("disjoint PR and batch member pass; unreadable waits",
               merge_priority.waits_for(c.state_dir, 9, lambda: {"g"}) is None
               and merge_priority.waits_for(c.state_dir, 1, lambda: {"f"}) is None
               and merge_priority.waits_for(c.state_dir, 9, lambda: None)))
open(c.state_dir + "/merge-batch/PRIORITY", "w").write("junk")
r.append(check("malformed PRIORITY: ignored and removed",
               merge_priority.read(c.state_dir) is None
               and not os.path.exists(c.state_dir + "/merge-batch/PRIORITY")))

# #1585: a refused hand-merge logs its reason, then the serial path
class RefuseCtx(Ctx):
    last_err = ""

    def call(self, cmd, *a):
        if cmd == "hand":
            self.last_err = "not merged: CI still running (build)"
            return 1, ""
        return super().call(cmd, *a)


c = RefuseCtx([1, 2])
drive(c, [1, 2])
r.append(check("refused merge: reason in log line, nothing merged",
               any("PR 1 refused (rc 1); serial path: not merged: CI still"
                   " running (build)" in m for m in c.logs)
               and not c.merged_list))
c = RefuseCtx([1, 2])
c.last_err = ""
c.call = lambda cmd, *a: (1, "x\nnot merged: stdout why\n") \
    if cmd == "hand" else Ctx.call(c, cmd, *a)
drive(c, [1, 2])
r.append(check("refused merge: stdout fallback when no stderr",
               any("serial path: not merged: stdout why" in m
                   for m in c.logs)))

# #1599: a stale last_err from an earlier call is not this PR's reason
c = RefuseCtx([1, 2])
c.last_err = "STALE from an earlier call"
c.call = lambda cmd, *a: (1, "not merged: fresh why\n") \
    if cmd == "hand" else Ctx.call(c, cmd, *a)
drive(c, [1, 2])
r.append(check("refused merge: stale last_err is not logged",
               any("serial path: not merged: fresh why" in m for m in c.logs)
               and not any("STALE" in m for m in c.logs)))


# #1657: all members merged/closed elsewhere -> prune empties the queue;
# the draft batch PR must be closed, not left open forever.
class CloseCtx(Ctx):
    def __init__(self, *a, **k):
        super().__init__(*a, **k)
        self.closed = []

    def call(self, cmd, *a):
        a = [str(x) for x in a]
        if cmd == "gh" and a[:2] == ["pr", "close"]:
            self.closed.append(a)
            return 0, ""
        return super().call(cmd, *a)


c = CloseCtx([])
merge_batch_sweep.save(c, {"queue": [[5, 6]], "depth": [0],
                           "token": None, "draft": 1415})
got = merge_batch_sweep.tick(c, [])
r.append(check("emptied batch: draft PR closed with branch",
               c.closed == [["pr", "close", "1415", "-R", "o/r",
                             "--delete-branch"]]))
r.append(check("emptied batch: bisect.json removed",
               not os.path.exists(merge_batch_sweep._path(c))
               and got == set()))

sys.exit(0 if all(r) else 1)
