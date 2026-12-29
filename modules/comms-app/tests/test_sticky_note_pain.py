"""Test for the sticky-note-pain clock job (#3943)."""
import atexit, os, shutil, subprocess, sys, tempfile, time

R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..")
sys.path.insert(0, os.path.join(R, "modules", "comms-app"))
import notes_chain as nc  # noqa: E402

JOB = os.path.join(R, "modules", "clock", "user-jobs-fast.d", "sticky-note-pain")
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
fails = []


def check(name, ok, info=""):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        fails.append(name)
        print("     ", info)


NOW = 1_800_000_000.0
real = time.time
S = os.path.join(T, "st")
os.mkdir(S)
for ask, age_min, ans in (("young", 59, 0), ("old", 61, 0), ("old answered", 61, 1)):
    time.time = lambda a=age_min: NOW - a * 60
    nid = nc.add(S, ask)
    if ans:
        time.time = lambda: NOW - 60
        nc.answer(S, nid, "done")
time.time = real

LOG = os.path.join(T, "calls")
FAKE = os.path.join(T, "fake-pain-raise")
with open(FAKE, "w") as f:
    f.write('#!/bin/sh\necho "$@" >> "%s"\n' % LOG)
os.chmod(FAKE, 0o755)


def run(state, raise_on):
    env = dict(os.environ, STATE_DIR=state, PAIN_RAISE_CMD=FAKE, NOW=str(NOW))
    env.pop("PAIN_RAISE", None)
    if raise_on:
        env["PAIN_RAISE"] = "1"
    p = subprocess.run([sys.executable, "-I", JOB], env=env, capture_output=True, text=True)
    return p


def calls():
    return open(LOG).read().splitlines() if os.path.exists(LOG) else []


p = run(S, True)
c = calls()
check("raise: exit 0, one call, for the open 61 min note",
      p.returncode == 0 and len(c) == 1 and "note-2" in c[0], (p, c))
run(S, True)
check("second pass: one more call", len(calls()) == 2, calls())
os.remove(LOG)
p = run(S, False)
check("no PAIN_RAISE: one 'would raise' line, no call",
      p.returncode == 0 and p.stdout.count("would raise") == 1 and not calls(), (p.stdout, calls()))
p = run(os.path.join(T, "none"), True)
check("missing notes file: exit 0, no call", p.returncode == 0 and not calls(), p)
with open(os.path.join(S, nc.NAME), "a") as f:
    f.write("junk\n")
p = run(S, True)
check("broken chain: exit 1, no call", p.returncode == 1 and not calls(), p)
sys.exit(1 if fails else 0)
