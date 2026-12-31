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
print('{"score":"%s","reason":"stub","quote":"not in the message"}' % s)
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
by = {x["quote"]: x["score"] for x in recs}
chk("angry message is pain", by.get("This is wrong again, stop it!") == "pain")
chk("plain request is neutral", by.get("Please list the files.") == "neutral")
chk("praise is pleasure", by.get("Great job, thank you") == "pleasure")
chk("quote copied from the message, not the model's invented one",
    "not in the message" not in by)
chk("record has all keys", all(k in recs[0] for k in
    ("id", "time", "source", "card", "agent", "score", "reason", "quote")))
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
print("passed %d, failed %d" % (P, F))
sys.exit(1 if F else 0)
