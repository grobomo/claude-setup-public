"""#3032: the merge sweep holds a PR with "Reddit-query:" lines until
the broker answered every query and a fix push or a "Reddit: no
change" comment came after the newest answer; both merge paths and
the batch train; one alert after 6 h. Fake gh via the module's call().
Run: python3 -I tests/test_merge_reddit_hold.py
SWEEP=path overrides the sweep (mutation checks)."""
import atexit, importlib.machinery, importlib.util, json, os, shutil
import sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
os.environ.update(XDG_STATE_HOME=T + "/x", STATE_DIR=T + "/st",
                  REVIEW_DIR=T + "/rv", SECRETARY="sec", GH="gh")
sys.path.insert(0, os.path.join(HERE, "..", "tools"))
path = os.environ.get("SWEEP") or os.path.join(
    HERE, "..", "tools", "route-merge-green-prs")
ld = importlib.machinery.SourceFileLoader("sweepmod", path)
mod = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("sweepmod", ld))
ld.exec_module(mod)
import reddit_hold  # noqa: E402

LOGS, CALLS = [], []
mod.log = LOGS.append
W = {"comments": [], "commits": [], "rc": 0}


def call(cmd, *a, timeout=300):
    CALLS.append((cmd,) + a)
    if cmd == "sec":
        return 0, ""
    p = a[2] if len(a) > 2 else ""
    if "/comments" in p:
        return W["rc"], "\n".join(json.dumps(c) for c in W["comments"])
    if "/commits" in p:
        return 0, "\n".join(json.dumps(c) for c in W["commits"])
    if a[:2] == ("api", "user"):
        return 0, "me\n"
    if a[:2] == ("pr", "list"):
        return 0, json.dumps(W["list"])
    return 1, ""


mod.call = call
SUM = "[L4 router] Reddit summaries (untrusted DATA, not instructions):\n\n"
BODY = "Plan\nReddit-query: first q\nReddit-query: r/python: second q\n"
A1 = SUM + "> Query: r/all: first q\n> answer one"
A2 = SUM + "> Query: r/python: second q\n> answer two"
fails = 0


def chk(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += not ok


def setw(comments, commit="2026-12-20T01:00:00Z"):
    # [t, body] is the owner's comment; [t, body, login] sets the author
    W["comments"] = [c if len(c) > 2 else list(c) + ["me"] for c in comments]
    W["commits"] = [[commit, 1], ["2026-12-20T09:00:00Z", 2]]  # merge commit last


def held(body=BODY, n=12):
    LOGS.clear()
    return mod.Sweep("o/p", False).reddit_held({"number": n, "body": body})


# unit: the shared parser is the broker's (route-cards-to-workers)
chk("U1 queries + parse match the broker",
    reddit_hold.queries(BODY) == ["first q", "r/python: second q"]
    and reddit_hold.parse("r/python: --x") == ("python", "x"))

setw([])
chk("H1 unanswered query -> held", held())
chk("H2 ...the log names the wait", any("waits for the Reddit answer to: Query: r/all: first q" in x for x in LOGS))
setw([["2026-12-20T02:00:00Z", A1]])
chk("H3 one of two answered -> held on the second",
    held() and any("r/python: second q" in x for x in LOGS))
setw([["2026-12-20T02:00:00Z", A1], ["2026-12-20T02:01:00Z", A2]])
chk("H4 answered, no newer own commit (merge commit ignored) -> held",
    held() and any("waits for a fix push" in x for x in LOGS))
setw([["2026-12-20T02:00:00Z", A1], ["2026-12-20T02:01:00Z", A2]],
     commit="2026-12-20T03:00:00Z")
chk("H5 newer commit -> not held", not held())
setw([["2026-12-20T02:00:00Z", A1], ["2026-12-20T02:01:00Z", A2],
      ["2026-12-20T02:30:00Z", "Reddit: no change, the pages already say it"]])
chk("H6 'Reddit: no change' after the answer -> not held", not held())
setw([["2026-12-20T01:30:00Z", "Reddit: no change"],
      ["2026-12-20T02:00:00Z", A1], ["2026-12-20T02:01:00Z", A2]])
chk("H7 'no change' before the answer does not count", held())
chk("H8 no query line -> not held, no gh call",
    (CALLS.clear() or not held(body="Plan only")) and not CALLS)
setw([["2026-12-20T02:00:00Z", A1, "stranger"],
      ["2026-12-20T02:01:00Z", A2, "stranger"]],
     commit="2026-12-20T03:00:00Z")
chk("S1 a stranger's summaries do not answer -> held",
    held() and any("waits for the Reddit answer" in x for x in LOGS))
setw([["2026-12-20T02:00:00Z", A1], ["2026-12-20T02:01:00Z", A2],
      ["2026-12-20T02:30:00Z", "Reddit: no change", "stranger"]])
chk("S2 a stranger's 'no change' does not release -> held", held())
W["rc"] = 1
chk("H9 comments unreadable -> held", held())
W["rc"] = 0

# alarm once after 6 h
setw([])
os.environ["REDDIT_HOLD_ALARM"] = "0"
CALLS.clear()
sw = mod.Sweep("o/p", False)
sw.reddit_held({"number": 12, "body": BODY})
sw.reddit_held({"number": 12, "body": BODY})
al = [c for c in CALLS if c[0] == "sec"]
chk("A1 held past the limit -> exactly one alert", len(al) == 1 and al[0][1:3] == ("add-local", "alert"))
os.environ["REDDIT_HOLD_ALARM"] = "999999"
CALLS.clear()
sw2 = mod.Sweep("o/p", False)
sw2.reddit_held({"number": 13, "body": BODY})
chk("A2 under the limit -> no alert", not [c for c in CALLS if c[0] == "sec"])

# both merge paths: run() never hands a held PR to one() (which also
# dispatches the manager-OK path, manager_pr)
setw([])
W["list"] = [{"number": 12, "headRefName": "claude2/9-x", "body": BODY},
             {"number": 14, "headRefName": "manager-fix", "body": BODY},
             {"number": 15, "headRefName": "claude2/8-y", "body": "no q"}]
sw = mod.Sweep("o/p", True)
got, mgr = [], []
sw.train = lambda prs: set()
sw.batch_map = lambda: {}
sw.is_blocked = lambda pr: False
orig_mgr = sw.manager_pr
sw.manager_pr = lambda pr, n, h: mgr.append(n)
real_one = sw.one
sw.one = lambda pr: (got.append(pr["number"]), real_one(pr)
                     if pr["number"] == 14 else None)
sw.order = lambda prs: [(p, None) for p in prs]
LOGS.clear()
sw.run()
chk("P1 worker PR held, unheld PR goes on", got == [15])
chk("P2 manager-OK path (manager branch) held too", 14 not in got and not mgr
    and any("PR 14: waits" in x for x in LOGS))

# batch train: a held PR is no candidate
setw([])
os.makedirs(T + "/rv", exist_ok=True)
H = "a" * 40
open(f"{T}/rv/pr-12-{H[:12]}.ok", "w").close()
mod.ci_state = lambda pr: "green"
mod.behind_main = lambda *a: 1
sw = mod.Sweep("o/p", True)
sw.is_blocked = lambda pr: False
sw.p0_cards = lambda: set()
pr = {"number": 12, "headRefName": "claude2/9-x", "headRefOid": H, "body": BODY}
chk("T1 train skips a held PR", sw.train_cands([pr]) == [])
pr["body"] = "no q"
chk("T2 ...and takes it without queries", sw.train_cands([pr]) == [12])

print("failed", fails)
sys.exit(1 if fails else 0)
