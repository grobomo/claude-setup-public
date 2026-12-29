#!/usr/bin/env python3
"""test_activity_chain.py (#3819, part of #1728): receptionist activity chain.

Appends 3 lines and reads them back; editing, cutting or reordering a
line raises ActivityError; the file is separate from receptionist-notes;
secret-shaped text is refused; files are 0600. PASS/FAIL lines, exit 1
on any failure.
"""
import atexit, os, shutil, stat, sys, tempfile

H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
import activity_chain as ac  # noqa: E402
import notes_chain as nc  # noqa: E402

fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


def broken(state):
    try:
        ac.read(state)
        return False
    except ac.ActivityError:
        return True


T = tempfile.mkdtemp(prefix="activity-")
atexit.register(shutil.rmtree, T, True)
S = os.path.join(T, "s")
os.mkdir(S)
P = os.path.join(S, ac.NAME)

check("empty state reads as []", ac.read(S) == [])
for i, k in enumerate(["question", "answer", "handoff"]):
    ac.append(S, "sid-%d" % i, k, "turn %d  text" % i)
got = ac.read(S)
check("3 lines read back in order",
      [(r["sid"], r["kind"], r["text"]) for r in got]
      == [("sid-0", "question", "turn 0 text"), ("sid-1", "answer", "turn 1 text"),
          ("sid-2", "handoff", "turn 2 text")], got)
check("first prev is empty, then linked",
      got[0]["prev"] == "" and got[1]["prev"] == got[0]["h"] and got[2]["prev"] == got[1]["h"])
check("file and head are 0600",
      stat.S_IMODE(os.stat(P).st_mode) == 0o600
      and stat.S_IMODE(os.stat(P + ".head").st_mode) == 0o600)
check("text capped", len(ac.append(S, "x", "k", "a " * 400)["text"]) == ac.TEXT_MAX)
lines = open(P).read().splitlines(True)
good = list(lines)
head = open(P + ".head").read()


def put(ls, h=None):
    open(P, "w").writelines(ls)
    if h is not None:
        open(P + ".head", "w").write(h)


put([lines[0], lines[1].replace("turn 1", "turn 9")] + lines[2:])
check("edited line raises", broken(S))
put(lines[:-1])
check("cut last line raises", broken(S))
put([lines[1], lines[0]] + lines[2:])
check("reordered lines raise", broken(S))
put(lines[1:])
check("cut first line raises", broken(S))
put(good, head)
check("restored chain reads again", len(ac.read(S)) == 4)

for bad in ["token: hunter2xyz", "ghp_" + "a" * 30]:
    try:
        ac.append(S, "x", "k", bad)
        check("secret refused: " + bad[:8], False)
    except ValueError:
        check("secret refused: " + bad[:8], True)
check("refused text not stored", len(ac.read(S)) == 4)

nc.add(S, "a sticky note")
check("separate file from receptionist-notes",
      ac.NAME != nc.NAME and len(ac.read(S)) == 4 and len(nc.open_notes(S)) == 1
      and "sticky" not in open(P).read())

print("failed %d" % len(fails))
sys.exit(1 if fails else 0)
