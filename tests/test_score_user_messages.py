#!/usr/bin/env python3
"""Tests for score-user-messages and rollup-user-sentiment (#4446)."""
import atexit, json, os, shutil, stat, subprocess, sys, tempfile

D = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
STATE, PROJ, STUB = T + "/state", T + "/proj", T + "/stub.py"
os.makedirs(PROJ + "/p1")
open(STUB, "w").write('''import sys
m = sys.stdin.read().split("MESSAGE:\\n", 1)[1].lower()
s = "pain" if "wrong again" in m else "pleasure" if "great job" in m else "neutral"
n = 6 if "strength six" in m else 3 if s == "pain" else 0
c = '"blocked"' if "wrong again" in m else '"rage"' if "unlisted" in m else '""'
if "no cause" in m:
    c = '""'
print('{"score":"%s","strength":%d,"cause":%s,"reason":"stub","quote":"not in the message"}' % (s, n, c))
''')
msgs = ["This is wrong again, stop it!", "Please list the files.",
        "Great job, thank you"]
with open(PROJ + "/p1/s.jsonl", "w") as f:
    for i, m in enumerate(msgs):
        f.write(json.dumps({"type": "user", "timestamp": "2099-01-01T00:0%d:00Z" % i,
                            "message": {"content": m}}) + "\n")
    f.write(json.dumps({"type": "user", "message": {"content": [
        {"type": "tool_result", "content": "wrong again"}]}}) + "\n")
    f.write(json.dumps({"type": "user", "message": {"content": "<system-reminder>x"}}) + "\n")
env = dict(os.environ, CLAUDE_SETUP_STATE=STATE,
           PLANNED_SCORE_CMD="python3 -I " + STUB, HOME=T)
P = F = 0


def chk(name, ok):
    global P, F
    print(("PASS  " if ok else "FAIL  ") + name)
    P, F = (P + 1, F) if ok else (P, F + 1)


def run(*a):
    return subprocess.run([sys.executable, "-I"] + list(a), env=env,
                          capture_output=True, text=True, cwd=T)


r = run(D + "/tools/score-user-messages", "--dir", PROJ)
chk("exit 0, 3 scored (tool results and reminders skipped)",
    r.returncode == 0 and "scored 3 new" in r.stdout)
p = STATE + "/user-sentiment.jsonl"
recs = [json.loads(l) for l in open(p)]
def by_rec(q):
    return [x for x in recs if x["quote"] == q][0]


by = {x["quote"]: x["score"] for x in recs}
chk("angry message is pain", by.get("This is wrong again, stop it!") == "pain")
chk("plain request is neutral", by.get("Please list the files.") == "neutral")
chk("praise is pleasure", by.get("Great job, thank you") == "pleasure")
chk("quote copied from the message, not the model's invented one",
    "not in the message" not in by)
chk("record has all keys", all(k in recs[0] for k in
    ("id", "time", "source", "card", "agent", "score", "strength", "cause", "reason", "quote")))
wa = [x for x in recs if x["score"] == "pain"][0]
chk("record with a listed cause keeps it, with strength", wa["cause"] == "blocked" and wa["strength"] == 3)
chk("record without a cause has an empty cause", by_rec("Please list the files.")["cause"] == "")
chk("log file mode is 600", stat.S_IMODE(os.stat(p).st_mode) == 0o600)
chk("calls log mode is 600",
    stat.S_IMODE(os.stat(STATE + "/user-sentiment-calls.log").st_mode) == 0o600)
chk("second run scores nothing new",
    "scored 0 new" in run(D + "/tools/score-user-messages", "--dir", PROJ).stdout)
top = {os.path.relpath(os.path.join(a, f), T) for a, _, fs in os.walk(T) for f in fs}
chk("only state dir, input and stub exist (nothing leaves the state dir)",
    all(x.startswith(("state/", "proj/")) or x == "stub.py" for x in top))
chk("no record text in the repo",
    subprocess.run(["grep", "-rl", "wrong again, stop", D + "/tools", D + "/wiki"],
                   capture_output=True).stdout == b"")
r = run(D + "/tools/rollup-user-sentiment", "--days", "36500")
chk("rollup names pain moment and counts",
    "pain 1  neutral 1  pleasure 1" in r.stdout and "wrong again" in r.stdout)
chk("rollup lines <= 38 columns", all(len(l) <= 38 for l in r.stdout.splitlines()))
chk("rollup cost is a limit percent, no dollars",
    "% of limit" in r.stdout and "$" not in r.stdout)
j = json.loads(run(D + "/tools/rollup-user-sentiment", "--days", "36500", "--json").stdout)
chk("json rollup counts", j["counts"]["pain"] == 1)
open(T + "/c.sh", "w").write('#!/bin/sh\necho \'{"time":"2099-01-02T00:00:00Z","source":"c/1","card":"7","agent":"a","text":"wrong again"}\'\n')
env["COMMENTS_CMD"] = "sh " + T + "/c.sh"
run(D + "/tools/score-user-messages", "--dir", PROJ)
chk("comment scored with its card",
    any(json.loads(l).get("card") == "7" for l in open(p)))
# strength / cause rules
with open(PROJ + "/p1/t.jsonl", "w") as f:
    for i, m in enumerate(["strength six please", "unlisted cause here"]):
        f.write(json.dumps({"type": "user", "timestamp": "2099-01-03T00:0%d:00Z" % i,
                            "message": {"content": m}}) + "\n")
r = run(D + "/tools/score-user-messages", "--dir", PROJ)
recs = [json.loads(l) for l in open(p)]
chk("strength 6 is refused (no record)",
    not any("strength six" in x["quote"] for x in recs) and "scored 1 new" in r.stdout)
chk("cause not on the list is dropped, record kept",
    by_rec("unlisted cause here")["cause"] == "")
# rollup: per-card change over time
with open(STATE + "/user-sentiment.jsonl", "a") as f:
    for t, sc, st in (("2099-02-01T01:00:00Z", "pain", 4), ("2099-02-01T02:00:00Z", "pain", 2),
                      ("2099-02-02T01:00:00Z", "pleasure", 3)):
        f.write(json.dumps({"id": t, "time": t, "source": "s", "card": "55", "agent": "a",
                            "score": sc, "strength": st, "cause": "", "reason": "r",
                            "quote": "q"}).replace('"score": "%s"' % sc, '"score": "%s"' % sc) + "\n")
j = json.loads(run(D + "/tools/rollup-user-sentiment", "--days", "36500", "--json").stdout)
c = j["cards"]["55"]
chk("rollup shows per-card change over time",
    (c["first"], c["last"], c["change"], c["n"]) == (-4, 3, 7, 3))
chk("rollup has per-day rows, not one average",
    j["daily"]["2099-02-01"]["signed"] == -6 and j["daily"]["2099-02-02"]["signed"] == 3)
chk("text rollup prints the card line and stays 38 wide",
    "#55 -4>+3 (+7) n3" in run(D + "/tools/rollup-user-sentiment", "--days", "36500").stdout
    and all(len(l) <= 38 for l in run(D + "/tools/rollup-user-sentiment", "--days", "36500").stdout.splitlines()))
print("passed %d, failed %d" % (P, F))
sys.exit(1 if F else 0)
