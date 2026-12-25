#!/usr/bin/env python3
"""group-two-down (#2793): three group nodes a b c, real deadman-check processes, temp dirs, fake ssh.

Fake ssh = writing group/NAME.json into the other nodes' dirs (what deadman-record --from does).
Time moves only through --at. Sequence: all beat, nothing alerts; a and b stop together:
only c alerts, once for each; a returns: c sends one recovered for a; c never beat nothing.
Exit 0 pass, 1 fail.
"""
import glob, json, os, shutil, subprocess, sys, tempfile

REPO = os.environ["REPO"]
CHECK = os.path.join(REPO, "modules", "deadman", "deadman-check")
T = tempfile.mkdtemp()
NAMES = "abc"
t = int(open(os.environ["HUB_CLOCK_FILE"]).read())
open(os.path.join(T, "peers"), "w").write("".join("%s ssh-%s 5\n" % (n, n) for n in NAMES))


def fail(msg):
    shutil.rmtree(T, True)
    print("FAIL: " + msg)
    sys.exit(1)


def beat(src):
    for n in NAMES.replace(src, ""):
        os.makedirs(os.path.join(T, n, "group"), exist_ok=True)
        with open(os.path.join(T, n, "group", src + ".json"), "w") as f:
            json.dump({"from_at": t, "at": t}, f)


def check(n):
    env = dict(os.environ, DEADMAN_DIR=os.path.join(T, n), GROUP_PEERS=os.path.join(T, "peers"), GROUP_SELF=n,
               GROUP_BEAT="/nonexistent", DEADMAN_CHANNELS="file:" + os.path.join(T, "out-" + n), PYTHONPATH="")
    env.pop("HUB_CLOCK_FILE", None)
    r = subprocess.run(["python3", "-I", CHECK, "--at", str(t)], env=env, capture_output=True, text=True)
    if r.returncode != 0:
        fail("deadman-check on %s exit %d: %s" % (n, r.returncode, r.stderr))


def step(minutes, alive):
    global t
    t += 60 * minutes
    for n in alive:
        beat(n)
    for n in alive:  # a stopped node runs nothing: no beat, no check
        check(n)


def sent(kind):
    return {n: sorted(os.path.basename(f) for f in glob.glob(os.path.join(T, "out-" + n, kind + "-*.txt"))) for n in NAMES}


step(5, "abc"); step(5, "abc"); step(5, "abc")
if any(sent("alert").values()):
    fail("alert while all nodes beat: %s" % sent("alert"))
step(3, "c"); step(3, "c")  # a and b stop together
want = {"a": [], "b": [], "c": ["alert-group-down-a.txt", "alert-group-down-b.txt"]}
if sent("alert") != want:
    fail("alerts %s, want only c, once per node: %s" % (sent("alert"), want))
step(3, "c"); step(3, "c")
if sent("alert") != want:
    fail("a second alert later: %s" % sent("alert"))
step(1, "ac")
rec = sent("recovered")
if rec != {"a": [], "b": [], "c": ["recovered-group-down-a.txt"]}:
    fail("recovered after a returns: %s" % rec)
shutil.rmtree(T, True)
print("ok group-two-down: a and b stop, only c alerts once for each, one recovered for a")
