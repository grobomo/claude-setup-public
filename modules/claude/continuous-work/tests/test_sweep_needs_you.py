#!/usr/bin/env python3
"""test_sweep_needs_you.py: the hourly needs-you sweep (#575).

Loads the real comms app (its open_asks / card_group rule runs) with a
fake GitHub (app.gh) and a fake board (app.board), then checks: which
cards count, the ask text, the three thresholds, the once-a-day dedupe,
the gsu merge hint, and the files main() writes.
Run: python3 -I test_sweep_needs_you.py ; exit 1 on any FAIL.
"""
import atexit, shutil
import importlib.util, json, os, sys, tempfile
import contextlib, io


def _tmp():
    """A temp folder removed when the test ends (#1020)."""
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    return d


H = os.path.dirname(os.path.abspath(__file__))
T = _tmp()
os.environ["STATE_DIR"] = T  # before the app loads: its token file goes here
os.environ["SECRETARY_DB"] = os.path.join(T, "secretary.db")  # missing: no reminders (#3916)
os.environ["ROUTE_FLAGS"] = os.path.join(T, "worker-flags.jsonl")
sp = importlib.util.spec_from_file_location("sweep", os.path.join(H, "..", "sweep-needs-you.py"))
sw = importlib.util.module_from_spec(sp)
sp.loader.exec_module(sw)
sw.held_by_switch = lambda: {2148}  # never run the real tools/approval-queue
app = sw.load_app()
RB = os.path.join(app.STATE, "reception-board.txt")  # #3264: fresh copy
open(RB, "w").close()  # mtime now: the fixed small test clocks see it fresh
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


def iss(n, title="t", comments=1, body="", labels=()):
    return {"number": n, "title": title, "comments": comments, "body": body,
            "labels": [{"name": x} for x in labels], "id": 9000 + n}


def com(n, cid, body):
    return {"id": cid, "issue_url": f"https://api.github.com/repos/o/r/issues/{n}", "body": body}


ISSUES = [iss(1, "Merge docs?"), iss(2, "Wait col"), iss(3, "Run gsu for X"),
          iss(4, "Queued plain"), iss(5, "Answered"), {**iss(6), "pull_request": {}}]
COMMENTS = [  # newest first, as the API call asks
    com(5, 15, "[user1] yes"),
    com(5, 14, "[claude] Ship it?\n<!-- ask: yes | no -->"),
    com(1, 11, "[claude] Merge the two docs pages?\nmore\n<!-- ask: yes | no -->"),
    com(2, 12, "[claude] status note"), com(3, 13, "[claude] note"), com(4, 16, "[claude] x")]
gh_fail = []
EV = {"steps": [], "runs": [], "deploys": []}  # #1115: what main and Actions hold


def fake_gh(path, *a, **k):
    if gh_fail:
        raise RuntimeError("HTTP 502")
    if "/contents/wiki/queue/deploy-requests.json" in path:
        import base64
        return {"content": base64.b64encode(json.dumps(
            [{"kind": "deploy-fleet", "card": c} for c in EV["deploys"]]).encode()).decode()}
    if "/contents/wiki/queue" in path:
        return [{"name": f"{n}.steps"} for n in EV["steps"]] + [{"name": "allowlist.txt"}]
    if "/actions/runs" in path:
        return {"workflow_runs": [{"display_title": t, "head_commit": {"message": m}}
                                  for t, m in EV["runs"]]}
    return COMMENTS if "/issues/comments" in path else ISSUES


app.REPO = "o/r"
app.gh = fake_gh
app.board = lambda full=False, raw=False: {1: "Queued", 2: "Waiting on user",
                                           3: "Pending approval", 4: "Queued", 5: "Queued"}

OLD = {1: ["[claude] Merge the two docs pages?\nmore\n<!-- ask: yes | no -->"]}
app.issue_comments = lambda n: [{"body": x} for x in OLD.get(n, [])]
cards = {c["n"]: c for c in sw.needs_you(app)}
check("1 counts open ask, Waiting column, Pending approval", sorted(cards) == [1, 2, 3])
check("2 answered ask, plain Queued and PRs are left out", not {4, 5, 6} & set(cards))
check("3 groups from the app rule", cards[1]["grp"] == app.NEEDS_DECISION
      and cards[3]["grp"] == app.NEEDS_APPROVAL)
check("4 ask text = question line + options", cards[1]["ask"] == "Merge the two docs pages? [yes | no]")
check("5 no marker: says the column", "Waiting on user" in cards[2]["ask"])

# #1165: card 2's ask is not in the 100-comment window, only in its thread
OLD[2] = ["[claude] Old question?\n<!-- ask: red | blue -->"]
old_card = {c["n"]: c for c in sw.needs_you(app)}[2]
check("5b ask older than the recent window still shows its options",
      old_card["ask"] == "Old question? [red | blue]")
del OLD[2]

H1 = 3600


def c(n, grp="Needs decision", ask="q?", title="t"):
    return {"n": n, "grp": grp, "ask": ask, "title": title}


row, st = sw.sweep([c(1), c(2), c(3)], {}, 1000)
check("6 three fresh cards: no flag", row is None and st["cards"]["1"]["first"] == 1000)
row, _ = sw.sweep([c(1), c(2), c(3), c(4)], {}, 1000)
check("7 four cards: flag, kind needs-you", row and row["kind"] == "needs-you"
      and "4 cards need the user" in row["text"])
check("8 flag lists every card with its ask", row and all(f"#{n} Needs decision, 0 h: q?" in row["full"]
                                                          for n in (1, 2, 3, 4)))
old = {"cards": {"1": {"first": 0, "flagged": None}}}
row, _ = sw.sweep([c(1)], old, 23 * H1)
check("9 one card at 23 h: no flag", row is None)
row, _ = sw.sweep([c(1)], old, 25 * H1)
check("10 one card at 25 h: flag, wait shown", row and "waiting over 24 h" in row["text"]
      and "#1 Needs decision, 25 h" in row["full"])
A = "Needs approval"
row, _ = sw.sweep([c(1, A, "Run gsu? [ok]"), c(2, A, "run gsu too")], {}, 1000)
check("11 two gsu asks: merge hint #559", row and "2 cards ask for gsu (#1 #2)" in row["text"]
      and "#559" in row["text"])
row, _ = sw.sweep([c(1, A, "Run gsu?"), c(2, "Needs decision", "gsu or not?")], {}, 1000)
check("12 gsu in a decision card is no gsu ask", row is None)
row, _ = sw.sweep([c(1, A, "x", "gsu plan for Y"), c(2, A, "y", "gsu plan for Z")], {}, 1000)
check("12b gsu only in the title is no gsu ask (#2227)", row is None)
row, _ = sw.sweep([c(1, A, "deploy tap"), c(2, A, "deploy tap")], {}, 1000)
check("13 two approvals without gsu: no flag", row is None)

# #2227: asks already folded into the approval queue
def cq(n, via="", queue=False, **k):
    return {**c(n, **k), "via": via, "queue": queue}


five = [cq(559, queue=True, grp=A, ask="Approval queue: gsu [gsu done | hold]"),
        cq(1970, ask="Decide? [a | b]"),
        cq(2148, "held", grp=A, ask="How to test #2148: [ok | problem]", title="gsu switch"),
        cq(2212, "queue", grp=A, ask="How to test #2212: [ok | problem]"),
        cq(2213, "queue", grp=A, ask="Run gsu? [ok]")]
row, _ = sw.sweep(five, {}, 1000)
check("12c folded cards: no need-the-user line, no gsu line, no flag", row is None)
row, _ = sw.sweep([cq(1, grp=A, ask="Run gsu?"), cq(2, grp=A, ask="gsu too")], {}, 1000)
check("12d two gsu asks with no queue ask: hint stays", row and "make it one approval-queue run" in row["text"])
row, _ = sw.sweep([cq(n) for n in (1, 2, 3, 4)], {}, 1000)
check("12e four you cards: need-the-user line stays", row and "4 cards need the user" in row["text"])
row, _ = sw.sweep(five + [cq(7), cq(8)], {}, 1000)
check("12f flag still lists folded cards on their own lines", row
      and "in the approval queue: #2212 #2213" in row["full"]
      and "held by a switch: #2148" in row["full"] and "5 cards need" not in row["text"]
      and "#2212 Needs" not in row["full"])
cs = [{**c(559, A, "q"), "queue": True, "listed": {2212, 2213}},
      {**c(2148, A, "t"), "queue": False, "listed": set()},
      {**c(2212, A, "t"), "queue": False, "listed": set()},
      {**c(1970, "Needs decision", "t"), "queue": False, "listed": set()}]
sw.mark_folded(cs, A)
check("12g mark_folded: queue ask lists, switch holds, others none",
      [x["via"] for x in cs] == ["", "held", "queue", ""])
body = "Approval queue: 2 card(s).\n```text\n#2212 gsu: a\n#2213 gsu: b\n#9 you: c\n```\n"
check("12h queue lines read as listed cards", sorted(map(int, sw.QUEUE_LINE.findall(body))) == [2212, 2213])
check("12i held line read from approval-queue stderr",
      sw.HELD_LINE.findall("#2148 held: switch s reads x, needs y\n") == ["2148"])

four = [c(1), c(2), c(3), c(4)]
row, st = sw.sweep(four, {}, 1000)
row2, st = sw.sweep(four, st, 1000 + H1)
check("14 same cards an hour later: no repeat", row is not None and row2 is None)
row3, st = sw.sweep(four + [c(5)], st, 1000 + 2 * H1)
check("15 a new card joins: flag again", row3 is not None and "#5" in row3["full"])
row4, st = sw.sweep(four + [c(5)], st, 1000 + 3 * H1)
check("16 then quiet again", row4 is None)
row5, st = sw.sweep(four + [c(5)], st, 1000 + 2 * H1 + 86400)
check("17 a day later: flag again (once per card per day)", row5 is not None)
_, st = sw.sweep([c(1)], st, 1000 + 2 * 86400)
_, st = sw.sweep([c(1), c(2)], st, 1000 + 2 * 86400 + 60)
check("18 a card that left restarts its clock", st["cards"]["2"]["first"] == 1000 + 2 * 86400 + 60
      and st["cards"]["1"]["first"] == 1000)

# main(): files. Five cards on the fake board -> one flag row.
ISSUES += [iss(7, "a"), iss(8, "b")]
b = app.board
app.board = lambda full=False, raw=False: {**b(), 7: "Waiting on user", 8: "Waiting on user"}
F, S = os.environ["ROUTE_FLAGS"], os.path.join(T, "needs-you-sweep.json")
rc = sw.main(["--dry-run"], app, 5000)
check("19 dry run writes nothing", rc == 0 and not os.path.exists(F) and not os.path.exists(S))
rc = sw.main([], app, 5000)
rows = [json.loads(l) for l in open(F)]
check("20 run writes one needs-you row and the state", rc == 0 and len(rows) == 1
      and rows[0]["kind"] == "needs-you" and rows[0]["worker"] == "needs-you-sweep"
      and os.path.exists(S))
sw.main([], app, 5000 + H1)
check("21 next hour: still one row", len(open(F).read().splitlines()) == 1)
gh_fail.append(1)
check("22 GitHub down: exit 1, no row", sw.main([], app, 5000 + 90000) == 1
      and len(open(F).read().splitlines()) == 1)

# Auto-queue (#1111): Waiting cards with no open ask go to Queued.
FULL = {  # every comment of a card, oldest first (as the API lists them)
    21: ["[claude] note, no marker"],
    22: ["[claude] Ship?\n<!-- ask: yes | no -->"],
    23: ["[claude] Ship?\n<!-- ask: yes | no -->", "[user1] yes"],
    24: ["[claude] gsu plan, no marker"],
    25: ["[claude] How to test\n<!-- ask: ok | problem -->"],
}
gh_fail.clear()
EV["steps"] = [24]  # card 24 is Pending approval with a steps file
ISSUES[:] = [iss(n, f"c{n}") for n in FULL]
app.issue_comments = lambda n: [{"body": x} for x in FULL.get(n, [])]
app.board = lambda full=False, raw=False: {21: "Waiting on user", 22: "Waiting on user",
                                           23: "Waiting on user", 24: "Pending approval",
                                           25: "Waiting on user"}
for f in (F, S):
    os.path.exists(f) and os.remove(f)
moved = []
mv = lambda n, d="Queued": moved.append(n if d == "Queued" else (n, d)) or True
sw.main([], app, 10000, mv)
check("23 first run: nothing moved yet", moved == [])
sw.main([], app, 10000 + 600, mv)
check("24 second run 10 min later: still nothing", moved == [])
sw.main([], app, 10000 + 900, mv)
check("25 no marker: moved after 2nd run >= 15 min (test 1)", 21 in moved)
check("26 open ask: not moved (test 2)", 22 not in moved)
check("27 ask answered by the user: moved (test 3)", 23 in moved)
check("28 Pending approval, no ask: not moved (test 4)", 24 not in moved)
check("28b open ok|problem test prompt: -> Verify, never Queued",
      (25, "Verify") in moved and 25 not in moved)
check("29 moved cards leave the state", json.load(open(S))["noask"] == {})
os.remove(S)
moved.clear()
sw.main([], app, 20000, mv)
sw.main(["--dry-run"], app, 20000 + 900, mv)
check("30 --dry-run: no board call (test 5)", moved == [])
st, _ = sw.auto_queue([21], {"noask": {"21": 0, "99": 0}}, 100)
check("31 a card that leaves is forgotten", _["noask"] == {"21": 0} and st == [])
# 2 pages of open issues (#1111 review): the Waiting card is on page 2.
P1 = [iss(n, f"p{n}") for n in range(1100, 1000, -1)]  # a full page
P2 = [iss(510, "old waiting")]
pages = []


def paged_gh(path, *a, **k):
    pages.append(path)
    return P2 if "page=2" in path else (P1 if "page=1" in path else [])


app.gh = paged_gh
FULL[510] = ["[claude] note, no marker"]
app.board = lambda full=False, raw=False: {510: "Waiting on user"}
os.path.exists(S) and os.remove(S)
moved.clear()
sw.main([], app, 30000, mv)
sw.main([], app, 30000 + 900, mv)
check("32 Waiting card on page 2 is read and moved", moved == [510])
check("33 stops after the short page", not any("page=3" in p for p in pages))

# Pending approval (#1115): a card there needs a real pending item.
app.gh = fake_gh
P = {31: "a steps file", 32: "a waiting run", 33: "a deploy-queue run",
     34: "an approval ask", 35: "nothing", 36: "an ask that is only a decision",
     37: "only an ok|problem test ask"}
FULL = {31: ["[claude] gsu"], 32: ["[claude] deploy"], 33: ["[claude] deploy"],
        34: ["[claude] Tap?\n<!-- ask: yes | no -->\n<!-- ask-kind: approval -->"],
        35: ["[claude] nothing here"],
        36: ["[claude] Pick?\n<!-- ask: a | b -->"],
        37: ["[claude] How to test\n<!-- ask: ok | problem -->"]}
EV.update(steps=[31], runs=[("Deploy", "fix thing (#32)"), ("Deploy", "no number")],
          deploys=[33])
ISSUES[:] = [iss(n, P[n]) for n in P]
app.board = lambda full=False, raw=False: {n: "Pending approval" for n in P}
for f in (F, S):
    os.path.exists(f) and os.remove(f)
moved, said = [], []
mv = lambda n, dest="Queued": moved.append(n if dest == "Queued" else (n, dest)) or True
sy = lambda ref: said.append(ref) or True
sw.main([], app, 30000, mv, sy)
check("34 1st run: nothing moved, nothing said", moved == [] and said == [])
sw.main([], app, 30000 + 900, mv, sy)
check("35 2nd run: empty -> Queued (said), decision-only -> Waiting on user (#1165)",
      moved == [35, (36, "Waiting on user"), (37, "Verify")]
      and said == [f"{app.REPO}#35"])
check("36 kept: steps (a), waiting run (b), deploy queue (b), approval ask (c)",
      not {31, 32, 33, 34} & {m if isinstance(m, int) else m[0] for m in moved})
check("36b test-ask-only Pending card -> Verify, no say (#1088)",
      (37, "Verify") in moved and f"{app.REPO}#37" not in said)
check("37 moved cards leave the state", json.load(open(S))["nopend"] == {})
check("38 no-pending text is the card's", sw.NO_PENDING_SAY.startswith("No pending approval found")
      and sw.NO_PENDING_SAY.endswith("back to Queued"))
os.remove(S)
moved.clear(); said.clear()
sw.main([], app, 40000, mv, sy)
ISSUES[:] = [iss(n, P[n]) for n in P if n != 35]  # #35 left the column: forgotten
sw.main([], app, 40000 + 900, mv, sy)
check("39 a card that left the list is not moved", 35 not in moved)
os.remove(S)
moved.clear(); said.clear()
ISSUES[:] = [iss(n, P[n]) for n in P]
sw.main([], app, 50000, mv, sy)
sw.main(["--dry-run"], app, 50000 + 900, mv, sy)
check("40 --dry-run: no board call, no say, no state change",
      moved == [] and said == [] and "35" in json.load(open(S))["nopend"])
EV["runs"] = []
EV["steps"] = []
gh_fail.clear()
real = fake_gh
def broken(path, *a, **k):
    if "/actions/runs" in path:
        raise RuntimeError("HTTP 502")
    return real(path, *a, **k)
app.gh = broken
os.remove(S)
sw.main([], app, 60000, mv, sy)
sw.main([], app, 60000 + 900, mv, sy)
check("41 runs unreadable: nothing moved (fail safe)", moved == [] and said == [])
app.gh = real
# deploy entry for N and no run waiting yet: still pending (manager starts runs by hand, #717)
EV.update(steps=[], runs=[], deploys=[35])
ev = sw.pending_evidence(app)
check("42 deploy entry, no runs: pending_why is run", sw.pending_why(35, "", ev) == "run")
os.path.exists(S) and os.remove(S)
moved.clear(); said.clear()
sw.main([], app, 70000, mv, sy)
sw.main([], app, 70000 + 900, mv, sy)
check("43 deploy entry, no runs: #35 not moved", 35 not in moved and f"{app.REPO}#35" not in said)
# #2710: a card like #1906: PR merged, test ask open, then back in Queued/Now.
PRS = [{"title": "#51 fix thing", "merged_at": "2026-12-21T20:00:00Z"},
       {"title": "#53 closed unmerged", "merged_at": None}]
V = {51: "Queued", 52: "Now", 53: "Queued", 54: "Queued", 55: "Verify", 56: "Queued"}
PRS += [{"title": "#52 x", "merged_at": "z"}, {"title": "#54 x", "merged_at": "z"},
        {"title": "#55 x", "merged_at": "z"}]
TA = "[claude] How to test\n<!-- ask: ok | problem -->"
FULL = {51: [TA], 52: [TA], 53: [TA], 54: ["[claude] How to test\n<!-- ask: ok | problem -->", "[user1] ok"],
        55: [TA], 56: [TA]}  # 56: open ask but no merged PR


def gh2(path, *a, **k):
    return PRS if "/pulls?" in path else [iss(n, f"c{n}") for n in V]


app.gh = gh2
app.issue_comments = lambda n: [{"body": x} for x in FULL.get(n, [])]
app.board = lambda full=False, raw=False: dict(V)
for f in (F, S):
    os.path.exists(f) and os.remove(f)
moved.clear()
sw.main([], app, 60000, mv, sy)
check("44 1st run: nothing moved yet", moved == [])
sw.main([], app, 60000 + 900, mv, sy)
check("45 merged PR + open ask in Queued -> Verify; others stay",
      moved == [(51, "Verify")])
buf = io.StringIO()
with contextlib.redirect_stdout(buf):
    moved.clear()
    sw.main(["--list-strays"], app, 70000, mv, sy)
    sw.main(["--list-strays"], app, 70000 + 900, mv, sy)
out = buf.getvalue()
check("46 --list-strays names Queued and Now cards, moves none",
      moved == [] and "#51 in Queued" in out and "#52 in Now" in out
      and "#53" not in out and "#54" not in out and "#55" not in out
      and "#56" not in out)

# #3146: a thread is re-read only when the issue's updated_at changed
CP = os.path.join(T, "needs-you-thread-cache.json")
UPD = {61: "a", 62: "a"}
calls = []


def gh3(path, *a, **k):
    return [{**iss(n, f"w{n}"), "updated_at": u} for n, u in UPD.items()]


def ic3(n):
    calls.append(n)
    return [{"body": "[claude] note"}]


app.gh, app.issue_comments = gh3, ic3
app.board = lambda full=False, raw=False: {n: "Waiting on user" for n in UPD}
for f in (F, S, CP):
    os.path.exists(f) and os.remove(f)
moved.clear()
sw.main([], app, 80000, mv, sy)
check("47 run 1 reads each Waiting card once", sorted(calls) == [61, 62])
calls.clear()
sw.main([], app, 80000 + 900, mv, sy)
check("48 run 2, same updated_at: 0 reads, same result",
      calls == [] and sorted(moved) == [61, 62])
calls.clear()
UPD[62] = "b"
sw.main([], app, 80000 + 1800, mv, sy)
check("49 one changed updated_at: exactly 1 read", calls == [62])
del UPD[61]
sw.main([], app, 80000 + 2700, mv, sy)
with open(CP, encoding="utf-8") as f:
    cache = json.load(f)
check("50 a closed issue drops out of the cache", list(cache) == ["62"])

# #3155: a cached thread older than NEEDS_YOU_THREAD_MAX_AGE is re-read
UPD.clear()
UPD[63] = "a"
NOW3 = 90000


def run_cached(entry, env=None):
    with open(CP, "w", encoding="utf-8") as f:
        json.dump({"63": entry} if entry else {}, f)
    calls.clear()
    os.environ.pop("NEEDS_YOU_THREAD_MAX_AGE", None)
    if env is not None:
        os.environ["NEEDS_YOU_THREAD_MAX_AGE"] = env
    sw.main([], app, NOW3, mv, sy)
    os.environ.pop("NEEDS_YOU_THREAD_MAX_AGE", None)
    return list(calls)


B = ["[claude] note"]
check("51 same updated_at, read_at 2 days old: 1 read",
      run_cached({"updated_at": "a", "read_at": NOW3 - 2 * 86400,
                  "bodies": B}) == [63])
check("52 same updated_at, read_at now: 0 reads",
      run_cached({"updated_at": "a", "read_at": NOW3,
                  "bodies": B}) == [])
check("53 no read_at counts as old: 1 read",
      run_cached({"updated_at": "a", "bodies": B}) == [63])
with open(CP, encoding="utf-8") as f:
    c3 = json.load(f)
check("54 the re-read stores read_at", c3["63"].get("read_at") == NOW3)
check("55 MAX_AGE=abc -> default: 2 h old 0, 2 days old 1",
      run_cached({"updated_at": "a", "read_at": NOW3 - 7200,
                  "bodies": B}, "abc") == []
      and run_cached({"updated_at": "a", "read_at": NOW3 - 2 * 86400,
                      "bodies": B}, "abc") == [63])
check("56 MAX_AGE=-5 -> default; MAX_AGE=60 -> 2 h old re-read",
      run_cached({"updated_at": "a", "read_at": NOW3 - 7200,
                  "bodies": B}, "-5") == []
      and run_cached({"updated_at": "a", "read_at": NOW3 - 7200,
                      "bodies": B}, "60") == [63])

# #3264: a stale columns copy -> WARNING, no column moves; fresh -> moves.
app.board = lambda full=False, raw=False: {63: "Waiting on user"}
N9 = 1e9


def run_aged(age):
    os.utime(RB, (N9 - age, N9 - age))
    for f in (S, CP):
        os.path.exists(f) and os.remove(f)
    got, err = [], io.StringIO()
    m = lambda n, d="Queued": got.append(n) or True  # noqa: E731
    with contextlib.redirect_stderr(err):
        sw.main([], app, N9, m, sy)
        sw.main([], app, N9 + 900, m, sy)
    return got, err.getvalue()


got, err = run_aged(3 * app.BOARD_MAX_AGE)
check("57 stale copy: no move, WARNING on stderr", got == []
      and "<4>sweep-needs-you: WARNING columns copy stale" in err
      and "no column moves this run" in err)
got, err = run_aged(60)
check("58 fresh copy: moves as before", got == [63] and "WARNING" not in err)
os.remove(RB)
check("59 missing copy counts as stale",
      sw.stale_columns(app, N9) == float("inf"))

# #1442: answer_now moves one Waiting card at once (no 2 sightings)
open(RB, "w").close()  # fresh columns copy again (59 removed it)
real_gh, real_ic, real_board = app.gh, app.issue_comments, app.board
CARDS = {61: iss(61), 62: iss(62), 63: iss(63), 64: iss(64)}
FULL2 = {61: ["[claude] Ship?\n<!-- ask: yes | no -->", "[user1] yes, go on"],
         62: ["[claude] Ship?\n<!-- ask: yes | no -->"],
         63: ["[claude] How to test\n<!-- ask: ok | problem -->"],
         64: ["[claude] Ship?\n<!-- ask: yes | no -->", "[user1] yes"]}
app.issue_comments = lambda n: [{"body": x} for x in FULL2.get(n, [])]
app.board = lambda full=False, raw=False: {61: "Waiting on user", 62: "Waiting on user",
                                           63: "Waiting on user", 64: "Queued"}
app.gh = lambda path, *a, **k: CARDS[int(path.rsplit("/", 1)[1])]
moved.clear()
mv2 = lambda n, d="Queued": moved.append((n, d)) or True
check("44 answered, no marker: Queued at once", sw.answer_now(app, "61", mv2) == "Queued"
      and moved == [(61, "Queued")])
moved.clear()
check("45 open ask: stays", sw.answer_now(app, "62", mv2) == "" and moved == [])
check("46 open test prompt: Verify", sw.answer_now(app, "63", mv2) == "Verify"
      and moved == [(63, "Verify")])
moved.clear()
check("47 not in Waiting: stays", sw.answer_now(app, "64", mv2) == "" and moved == [])
def down(path, *a, **k):
    raise RuntimeError("HTTP 502")
app.gh = down
check("48 gh read fails: nothing moves", sw.answer_now(app, "61", mv2) == "" and moved == [])
app.gh = lambda path, *a, **k: CARDS[61]
app.board = lambda full=False, raw=False: (_ for _ in ()).throw(RuntimeError("board down"))
check("49 board read fails: nothing moves", sw.answer_now(app, "61", mv2) == "" and moved == [])
app.board = lambda full=False, raw=False: {61: "Waiting on user"}
check("50 main --card N moves it", sw.main(["--card", "61"], app, 1, mv2) == 0
      and moved == [(61, "Queued")])
os.remove(RB)
moved.clear()
check("51 stale columns copy: answer_now moves nothing", sw.answer_now(app, "61", mv2) == "" and moved == [])
open(RB, "w").close()

# #3959: a rate-limit refusal is a skip; other read errors still fail.
def run_gh_error(msg):
    app.gh = lambda path, *a, **k: (_ for _ in ()).throw(RuntimeError(msg))
    app.board = lambda full=False, raw=False: {}
    moved.clear()
    fl = os.environ["ROUTE_FLAGS"]
    if os.path.exists(fl):
        os.remove(fl)
    b = io.StringIO()
    with contextlib.redirect_stdout(b):
        rc = sw.main([], app, 1, mv2)
    return rc, b.getvalue(), os.path.exists(fl), list(moved)
for nm, msg in (("primary", "HTTP 403: API rate limit exceeded for user ID 1."),
                ("secondary", "gh blocked by a GitHub secondary rate limit for 30 more seconds")):
    rc, out, row, mv = run_gh_error(msg)
    check(f"52 {nm} rate limit: skip, exit 0, no row, no move",
          rc == 0 and out.startswith("SKIP sweep-needs-you: rate limited:")
          and out.count("\n") == 1 and not row and mv == [])
rc, out, row, mv = run_gh_error("HTTP 502")
check("53 HTTP 502: still exit 1, no row", rc == 1 and not row and mv == [])

# #3916: an open secretary reminder keeps a Waiting card in Waiting.
import sqlite3
DB = os.environ["SECRETARY_DB"]
cn = sqlite3.connect(DB)
cn.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, kind TEXT, issue INTEGER,"
           " status TEXT, repo TEXT)")
cn.executemany("INSERT INTO items(kind,issue,status,repo) VALUES(?,?,?,?)", [
    ("reminder", 71, "waiting", "o/r"), ("reminder", 72, "given", "o/r"),
    ("reminder", 73, "done", "o/r"), ("reminder", 74, "waiting", "x/other")])
cn.commit(); cn.close()
CARDS.update({n: dict(CARDS[61], number=n) for n in (71, 72, 73, 74)})
app.board = lambda full=False, raw=False: {n: "Waiting on user" for n in (71, 72, 73, 74)}
app.gh = lambda path, *a, **k: CARDS[int(path.rsplit("/", 1)[1])]
buf = io.StringIO()
with contextlib.redirect_stdout(buf):
    r71 = sw.answer_now(app, "71", mv2)
moved.clear()
check("52 open reminder: stays Waiting, says so", r71 == "" and moved == []
      and "sweep-needs-you: #71 stays Waiting (open reminder)" in buf.getvalue())
for n, what in ((72, "given"), (73, "done"), (74, "another repo")):
    moved.clear()
    check(f"53 {what} reminder: still Queued", sw.answer_now(app, str(n), mv2) == "Queued"
          and moved == [(n, "Queued")])
os.remove(DB)
moved.clear()
check("54 missing DB: moves to Queued", sw.answer_now(app, "71", mv2) == "Queued")
open(DB, "w").write("not a database")
moved.clear()
check("55 unreadable DB: nothing moves", sw.answer_now(app, "71", mv2) == "" and moved == [])
os.remove(DB)
app.gh, app.issue_comments, app.board = real_gh, real_ic, real_board
print("failed", fails)
sys.exit(1 if fails else 0)
