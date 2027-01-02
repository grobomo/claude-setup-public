#!/usr/bin/env python3
"""test_p0_chips.py: the P0 chips on Now cards (#544).

While STATE/P0 is set, issue_list marks each Now card: "N" (the card
is N or labelled p0-of-N), "off" (a worker sits on a card outside the
P0), "" (no chip). The page draws the chips; no node here, so the
client part is checked as text. Run: python3 -I test_p0_chips.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import atexit, shutil
import importlib.util, json, os, re, sys, tempfile


def _tmp():
    """A temp folder removed when the test ends (#1020)."""
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    return d


H = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(H, "..", "serve-comms-app.py")
sp = importlib.util.spec_from_file_location("app", SRC)
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


def iss(n, *labels):
    return {"number": n, "title": f"t{n}", "updated_at": "2026-12-15",
            "labels": [{"name": x} for x in labels], "comments": 1}


chip = app.p0_chip
check("the P0 card itself", chip(iss(450), 450, "Now", "") == "450")
check("p0-of-450 part", chip(iss(7, "p0-of-450"), 450, "Now", "claude2") == "450")
check("other P0 part label", chip(iss(7, "p0-of-9"), 450, "Now", "claude2") == "off")
check("worker on non-P0 card", chip(iss(8), 450, "Now", "claude3") == "off")
check("no worker, non-P0 card: no chip", chip(iss(8), 450, "Now", "") == "")
check("no P0: no chip", chip(iss(450), None, "Now", "claude2") == "")
check("not a Now card: no chip", chip(iss(450), 450, "Queued", "") == "")

# issue_list end to end with the state read from a real STATE/P0 file
st = _tmp()
app.STATE = st
app.board = lambda full=False, raw=False: {450: "Now", 7: "Now", 8: "Now", 9: "Queued"}
app.now_workers = lambda: {7: "claude2", 8: "claude3"}
app.github_lists = lambda fresh=False: ({}, [iss(450), iss(7, "p0-of-450"), iss(8), iss(9, "p0-of-450")])


def zs():
    return {r["n"]: r["z"] for r in app.issue_list()}


check("no STATE/P0: all empty", set(zs().values()) == {""})
with open(os.path.join(st, "P0"), "w") as f:
    json.dump({"card": 450, "old": "P2", "who": "u", "when": "x"}, f)
z = zs()
check("P0 set: card and part get 450", z[450] == "450" and z[7] == "450")
check("P0 set: non-P0 worker card is off", z[8] == "off")
check("P0 set: Queued part has no chip", z[9] == "")

# #3949: an assigned worker's Now card says "assigned to #N"
assigns = {"claude3": "77"}
check("assign, P0 set: assign chip", chip(iss(8), 450, "Now", "claude3", assigns) == "assign:77")
check("assign, no P0: assign chip", chip(iss(8), None, "Now", "claude3", assigns) == "assign:77")
check("other worker: old rule", chip(iss(7), 450, "Now", "claude2", assigns) == "off")
check("assign, not Now: no chip", chip(iss(8), 450, "Queued", "claude3", assigns) == "")
os.makedirs(os.path.join(st, "ASSIGN"))
check("no assign files: none", app.worker_assigns() == {})
with open(os.path.join(st, "ASSIGN", "claude3"), "w") as f:
    f.write("#77\n")
with open(os.path.join(st, "ASSIGN", "claude2"), "w") as f:
    f.write("soon\n")
check("assign file read, bad one ignored", app.worker_assigns() == {"claude3": "77"})
z = zs()
check("issue_list: assigned card gets assign:77", z[8] == "assign:77")
check("issue_list: bad assign keeps old rule", z[7] == "450")
os.makedirs(os.path.join(st, "ASSIGN-UNTIL"))
with open(os.path.join(st, "ASSIGN-UNTIL", "claude3"), "w") as f:
    f.write("1798515600\n")  # 2026-12-29 03:40 UTC = 21:40 Central
check("until file adds Central time", app.worker_assigns() == {"claude3": "77@21:40"})
with open(os.path.join(st, "ASSIGN-UNTIL", "claude3"), "w") as f:
    f.write("later\n")
check("bad until file: chip without time", app.worker_assigns() == {"claude3": "77"})
os.remove(os.path.join(st, "ASSIGN", "claude3"))
check("assign cleared: old off chip back", zs()[8] == "off")
# #3950: the retired PIN dirs still read until the migration ran (new dir wins)
os.makedirs(os.path.join(st, "PIN"))  # retired-ok
with open(os.path.join(st, "PIN", "claude3"), "w") as f:  # retired-ok
    f.write("12\n")
check("retired PIN file still read", app.worker_assigns() == {"claude3": "12"})
with open(os.path.join(st, "ASSIGN", "claude3"), "w") as f:
    f.write("77\n")
check("ASSIGN file beats the retired PIN file", app.worker_assigns() == {"claude3": "77"})
os.remove(os.path.join(st, "PIN", "claude3"))  # retired-ok
os.remove(os.path.join(st, "ASSIGN", "claude3"))

# client text: chips, red style, banner count
src = open(SRC, encoding="utf-8").read()
# #4811: the P0 bar text moved to page_header.TOP_JS (served in app.js)
src += open(os.path.join(H, "..", "page_header.py"), encoding="utf-8").read()
check("row draws P0 chip instead of P", "p0chip(li,i)" in src and "\"P0 #\"+z" in src and "z==\"off\"" in src)
check("'not on P0' chip text", '"not on P0"' in src)
check("banner counts workers", '" workers on P0"' in src and "p0cnt()" in src)
check("chip CSS uses tokens", re.search(r"\.p0c\{[^}]*var\(--stop\)[^}]*var\(--on-accent\)", src) is not None)
check("assigned chip text", '"assigned to #"+a[0]' in src and '" until "' in src)
check("assigned chip calm tokens", re.search(r"\.asg\{[^}]*var\(--chipon\)[^}]*var\(--fg\)", src) is not None)
print("failed", fails)
sys.exit(1 if fails else 0)
