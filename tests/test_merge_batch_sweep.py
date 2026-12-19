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
        return 0, ""  # gh pr close

    def ci(self, n):
        self.ci_runs += 1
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
r.append(check("STOP file: no batch", c.nb == 0 and not c.merged_list))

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

# #1511: a failed build names itself in the log (last stderr line).
tc = rmg.TrainCtx(sw)
tc.build_cmd = "sh -c 'echo fatal: not a git repository >&2; exit 1' x"
logs = []
tc.log = logs.append
merge_batch_sweep._build(tc, {"queue": [[1]], "depth": [0]})
r.append(check("build failure logs its stderr",
               any("not a git repository" in m for m in logs)))

sys.exit(0 if all(r) else 1)
