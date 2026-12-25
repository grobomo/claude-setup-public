#!/usr/bin/python3 -I
"""#3001: one open scorecard card per metric. Fake board, fake say."""
import atexit, importlib.util, json, os, shutil, sys, tempfile, types

D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
os.environ["STATE_DIR"] = os.path.join(T, "state")
os.environ["CLAIM_GATE_HOOK"] = "/nonexistent"
spec = importlib.util.spec_from_file_location(
    "p", os.path.join(D, "post-daily-reflection.py"))
p = importlib.util.module_from_spec(spec)
spec.loader.exec_module(p)
fails = 0


def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond


def day_dir(name):
    d = os.path.join(T, name)
    os.makedirs(d)
    for n in ("facts.md", "patterns.md", "proposals.md"):
        open(os.path.join(d, n), "w").write("x")
    open(os.path.join(d, "scorecard.md"), "w").write(
        "## Scorecard\n\n- OVER: longest secretary item wait 90 min,"
        " item 7; limit 60\n")
    return d


def fake(board, calls):
    def runner(cmd, **kw):
        calls.append(cmd)
        if cmd[1] == "cards-json":
            return types.SimpleNamespace(
                returncode=0, stdout=json.dumps(board), stderr="")
        if cmd[1] == "add":
            return types.SimpleNamespace(
                returncode=0, stdout=f"board: #900 {cmd[3]}\n", stderr="")
        return types.SimpleNamespace(returncode=0, stdout="", stderr="")
    return runner


def card(n, title, state="OPEN"):
    return {"number": n, "title": title, "state": state}


M = "Reflection: scorecard: longest secretary item wait "
board = [card(10, M + "50 min, item 1; limit 40"),
         card(30, M + "70 min, item 2; limit 60"),
         card(40, M + "99 min", "CLOSED"),
         card(20, "Reflection: scorecard: workers idle 42 min")]
calls = []
rc = p.main([day_dir("a"), "o/r#9"], fake(board, calls))
adds = [c for c in calls if c[1] == "add" and "scorecard" in c[3]]
says = [c for c in calls if c[1] == "say" and c[2] != "o/r#9"]
check("same key open: rc 0", rc == 0)
check("same key open: no scorecard add", not adds)
check("one post, to the newest open card",
      len(says) == 1 and says[0][2] == "o/r#30")
body = open(says[0][4]).read() if says else ""
check("post has the line and an Evidence part",
      "item 7" in body and "Evidence:" in body)

calls = []
board2 = [card(40, M + "99 min", "CLOSED"),
          card(20, "Reflection: scorecard: workers idle 42 min")]
rc = p.main([day_dir("b"), "o/r#9"], fake(board2, calls))
adds = [c for c in calls if c[1] == "add" and "scorecard" in c[3]]
check("no open same-key card: one add", rc == 0 and len(adds) == 1)
check("no open same-key card: no card post",
      not [c for c in calls if c[1] == "say" and c[2] != "o/r#9"])
sys.exit(1 if fails else 0)
