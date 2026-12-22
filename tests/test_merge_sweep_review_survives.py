"""#2048: the post-merge review must outlive the sweep (oneshot unit,
KillMode=control-group kills leftovers), and a job that died with a
.lock and no .rc is retried once.
Run: python3 -I tests/test_merge_sweep_review_survives.py"""
import atexit, importlib.machinery, importlib.util, os
import shutil, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
os.makedirs(T + "/bin")
os.environ.update(XDG_STATE_HOME=T + "/x", STATE_DIR=T + "/st", PR_REPO="o/p",
                  REVIEW_DIR=T + "/rv", ROUTE_LIMITS=T + "/none.csv",
                  ROUTE_LOADAVG=T + "/load", ROUTE_MEMINFO=T + "/mem",
                  PATH=T + "/bin:" + os.environ["PATH"])
os.environ.pop("ROUTE_NO_SYSTEMD_RUN", None)
os.environ["INVOCATION_ID"] = "test"
os.makedirs(T + "/rv")
open(T + "/load", "w").write("0.1 0.1 0.1 1/1 1\n")
open(T + "/mem", "w").write("MemAvailable:  4000000 kB\n")
H = "b" * 40
fails = 0


def check(name, ok):
    global fails
    print(("ok   " if ok else "FAIL ") + name)
    fails += not ok


def stub(path, body):
    open(path, "w").write("#!/bin/sh\n" + body)
    os.chmod(path, 0o755)
    return path


# Fake systemd-run: models the cgroup. It runs the unit command only if
# the caller is still alive when it is done (a plain child of a dying
# sweep is "killed"); here: records args, then detaches fully.
stub(T + "/bin/systemd-run", f'echo "$@" >{T}/sr.args\n'
     'while [ "$1" != -- ]; do shift; done; shift\n'
     'setsid "$@" </dev/null >/dev/null 2>&1 &\n')
slow = stub(T + "/slow", "sleep 1\necho done\n")
os.environ["ROUTE_REVIEW_CMD"] = slow

# The sweep is a child process that starts the review and exits at once.
child = f'''
import importlib.machinery, importlib.util, sys
ld = importlib.machinery.SourceFileLoader("m", "{HERE}/../tools/route-merge-green-prs")
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("m", ld))
ld.exec_module(m)
sw = m.Sweep("o/p", False)
print(sw.start_review("PR 7", "7", "{H}"))
'''
r = subprocess.run([sys.executable, "-I", "-c", child], capture_output=True,
                   text=True, cwd=HERE + "/..")
check("sweep started the review", r.stdout.strip().endswith("True"))
args = open(T + "/sr.args").read() if os.path.exists(T + "/sr.args") else ""
check("went through systemd-run --user --collect --unit",
      "--user" in args and "--collect" in args and "--unit=claude-review-merged-pr-7-" in args)
rc = T + "/st/review-jobs/merged-pr-7-" + H[:12] + ".rc"
end = time.time() + 10
while time.time() < end and not os.path.exists(rc):
    time.sleep(0.1)
check("rc written after the sweep exited", os.path.exists(rc)
      and open(rc).read().strip() == "0")

# dead job: lock, no rc, nobody holding it
sys.path.insert(0, HERE + "/../tools")
ld = importlib.machinery.SourceFileLoader("m2", HERE + "/../tools/route-merge-green-prs")
mod = importlib.util.module_from_spec(importlib.util.spec_from_loader("m2", ld))
ld.exec_module(mod)
d = T + "/st/review-jobs/"
open(d + "merged-pr-8-" + H[:12] + ".lock", "w").close()
os.utime(d + "merged-pr-8-" + H[:12] + ".lock", (1, 1))  # #2218: old
check("lock, no rc, no holder: dead", mod.review_job_dead("8", H))
check("finished job (rc) is not dead", not mod.review_job_dead("7", H))
import fcntl
f = open(d + "merged-pr-8-" + H[:12] + ".lock")
fcntl.flock(f, fcntl.LOCK_EX)
check("lock held by a live process: not dead", not mod.review_job_dead("8", H))
fcntl.flock(f, fcntl.LOCK_UN)

# sweep_pending retries a dead started job once
sw = mod.Sweep("o/p", False)
sw.save_list("review-pending.json", [{"pr": "8", "card": "3", "head": H,
                                      "at": time.time(), "started": time.time() - 120}])
sw.sweep_pending()
rc8 = d + "merged-pr-8-" + H[:12] + ".rc"
end = time.time() + 10
while time.time() < end and not os.path.exists(rc8):
    time.sleep(0.1)
check("dead job retried: rc appears", os.path.exists(rc8))
row = sw.state_list("review-pending.json")[0]
check("retried is recorded", "retried" in row)
os.remove(rc8)
sw.sweep_pending()
time.sleep(2)
check("second death: not retried again", not os.path.exists(rc8))
print("fails", fails)
sys.exit(1 if fails else 0)
