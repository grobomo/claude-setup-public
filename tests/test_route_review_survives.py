"""#2513: the router's auto-review and exam start in their own user
unit (systemd-run) when the router runs in a unit (INVOCATION_ID),
so they outlive the wake tick; outside a unit, plain Popen.
Model: tests/test_merge_sweep_review_survives.py.
Run: python3 -I tests/test_route_review_survives.py"""
import atexit, os, re, shutil, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.environ.get("S") or HERE + "/../tools/route-cards-to-workers"
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
os.makedirs(T + "/bin")
os.makedirs(T + "/st")
fails = 0


def check(name, ok):
    global fails
    print(("ok   " if ok else "FAIL ") + name)
    fails += not ok


def stub(path, body):
    open(path, "w").write("#!/bin/sh\n" + body)
    os.chmod(path, 0o755)
    return path


# Fake systemd-run: records argv and env, then runs the command fully
# detached (as a real transient unit would).
stub(T + "/bin/systemd-run", f'echo "$@" >>{T}/sr.args\n'
     'while [ "$1" != -- ]; do shift; done; shift\n'
     'setsid "$@" </dev/null >/dev/null 2>&1 &\n')
stub(T + "/exam", 'echo "exam $EXAM_WORKER $1"\n')
base = dict(os.environ, PATH=T + "/bin:" + os.environ["PATH"],
            STATE_DIR=T + "/st", ROUTE_EXAM_CMD=T + "/exam",
            ROUTE_EXAM_AUTO_DIR=T + "/ea", EXAM=T + "/exam-root")
base.pop("ROUTE_NO_SYSTEMD_RUN", None)

# The router is a child that launches and exits at once (the tick).
child = f'''
import importlib.machinery, importlib.util, sys
ld = importlib.machinery.SourceFileLoader("m", "{SRC}")
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("m", ld))
ld.exec_module(m)
job = sys.argv[1]
m.launch_detached(["flock", "-n", job + ".lock", "sh", "-c", m.REVIEW_SH,
                   "sh", job, "30", "sh", "-c", "sleep 1; echo r"], "claude-review-pr-7-x")
print(m.exam_start("w1", False))
'''


def run(invocation, tag):
    e = dict(base)
    if invocation:
        e["INVOCATION_ID"] = "test"
    else:
        e.pop("INVOCATION_ID", None)
    return subprocess.run([sys.executable, "-I", "-c", child, T + "/job-" + tag],
                          capture_output=True, text=True, env=e, cwd=HERE + "/..")


def wait(p):
    end = time.time() + 10
    while time.time() < end and not os.path.exists(p):
        time.sleep(0.1)
    return os.path.exists(p)


r = run(True, "a")
check("in a unit: child ran: " + r.stderr[-200:], r.returncode == 0)
args = open(T + "/sr.args").read() if os.path.exists(T + "/sr.args") else ""
check("review via systemd-run --user --collect --unit",
      "--user" in args and "--collect" in args and "--unit=claude-review-pr-7-x" in args)
check("exam via systemd-run with EXAM_WORKER",
      "--unit=claude-exam-w1-" in args and "--setenv=EXAM_WORKER=w1" in args)
check("review rc written after the router exited",
      wait(T + "/job-a.rc") and open(T + "/job-a.rc").read().strip() == "0")
if os.path.exists(T + "/sr.args"):
    os.remove(T + "/sr.args")

r = run(False, "b")
check("no unit: systemd-run not used", not os.path.exists(T + "/sr.args"))
check("no unit: review still runs (Popen)", wait(T + "/job-b.rc"))

# The real call sites use the launcher (the review needs a full board
# to drive, so check its source; exam_start is driven above).
s = open(SRC).read()
m = re.search(r"def review\(self.*?\n    def ", s, re.S)
body = m.group(0) if m else ""
check("Router.review launches REVIEW_SH through launch_detached",
      re.search(r"launch_detached\(\[\"flock\"[^)]*REVIEW_SH", body) is not None
      and "subprocess.Popen" not in body)
sys.exit(1 if fails else 0)
