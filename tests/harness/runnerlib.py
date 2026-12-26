"""runnerlib (#1780): helpers for the runner-* scenario drivers.
Env from run-scenario: HUB_SOCK HUB_CLOCK_FILE REPO HARNESS_DIR STUB_PID."""
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import threading

E = os.environ
RUNNER = os.path.join(E["REPO"], "modules", "runner")
sys.path.insert(0, E["HARNESS_DIR"])
import hubclient  # noqa: E402

TMP = tempfile.mkdtemp()
STATE = os.path.join(TMP, "state")
SCRIPT = os.path.join(TMP, "claude-script.json")
os.environ["FAKE_CLAUDE_SCRIPT"] = SCRIPT


def cleanup():
    for pf in _pidfiles():  # never leave a run behind
        try:
            os.killpg(int(open(pf).read()), signal.SIGKILL)
        except (OSError, ValueError):
            pass
    for pid, _ in procs(TMP):  # a claude in its own group (a failed scenario)
        try:
            os.kill(pid, signal.SIGKILL)
        except OSError:
            pass
    shutil.rmtree(TMP, True)


def _pidfiles():
    d = os.path.join(STATE, "running")
    return [os.path.join(d, f) for f in os.listdir(d)] if os.path.isdir(d) else []


def fail(msg):
    print("FAIL: " + msg)
    cleanup()
    sys.exit(1)


def check(cond, msg):
    if not cond:
        fail(msg)
    print("ok: " + msg)


def api(method, path, body=None):
    if method == "POST" and path == "/tasks" and isinstance(body, dict):
        body = dict(body)  # #3278: dispatch skips a task with no role
        body["payload"] = dict({"role": "builder"}, **(body.get("payload") or {}))
    st, out = hubclient.call(E["HUB_SOCK"], method, path, body)
    if st >= 400:
        fail("%s %s -> %d %s" % (method, path, st, out))
    return out


def advance(sec):
    with open(E["HUB_CLOCK_FILE"]) as f:
        now = int(f.read())
    with open(E["HUB_CLOCK_FILE"] + ".tmp", "w") as f:
        f.write("%d\n" % (now + sec))
    os.replace(E["HUB_CLOCK_FILE"] + ".tmp", E["HUB_CLOCK_FILE"])


def set_script(steps):
    with open(SCRIPT, "w") as f:
        json.dump(steps, f)


def roles_dir(**over):
    """A roles dir with a builder that needs no systemd scope."""
    d = os.path.join(TMP, "roles")
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(RUNNER, "roles", "builder.json")) as f:
        r = json.load(f)
    r.update(scope=False, time_limit_s=120, kill_after_s=1, **over)
    with open(os.path.join(d, "builder.json"), "w") as f:
        json.dump(r, f)
    return d


def dispatch(*extra, roles=None):
    cut = os.path.join(TMP, "cut", "cutover")  # #3278: every pair new
    os.makedirs(cut, exist_ok=True)
    for k in ("replies", "review", "builds", "board"):
        with open(os.path.join(cut, k), "w") as f:
            f.write("new\n")
    os.environ["CUTOVER_STATE"] = os.path.join(TMP, "cut")
    slots = os.path.join(TMP, "slots.json")  # #3285: a run needs a free local account
    with open(slots, "w") as f:
        json.dump({"slots": [{"host": "local", "account": "acct%d" % i} for i in range(1, 4)]}, f)
    aw = os.path.join(TMP, "as-worker")  # fake: drop ACCOUNT STEP, run the rest as this user
    with open(aw, "w") as f:
        f.write('#!/bin/sh\nshift 2\nexec "$@"\n')
    os.chmod(aw, 0o755)
    os.environ["RUN_TASK_AS_WORKER"] = aw
    p = subprocess.run([sys.executable, "-I", os.path.join(RUNNER, "dispatch.py"),
                        "--sock", E["HUB_SOCK"], "--state-dir", STATE,
                        "--slots-file", slots, "--roles-dir", roles or roles_dir()] + list(extra),
                       capture_output=True, text=True, timeout=60)
    if p.returncode != 0:
        fail("dispatch exit %d: %s" % (p.returncode, p.stderr))
    return p.stdout


def alive(pid):
    try:
        with open("/proc/%d/stat" % pid) as f:
            return f.read().rsplit(")", 1)[1].split()[0] != "Z"
    except OSError:
        return False


def run_pid(task):
    with open(os.path.join(STATE, "running", task + ".pid")) as f:
        return int(f.read().split()[0])


def wait_until(cond, limit=20.0):
    """Bounded real-time poll; the fake clock is never waited on."""
    ev, left = threading.Event(), limit
    while left > 0:
        if cond():
            return True
        ev.wait(0.1)
        left -= 0.1
    return cond()


def procs(needle):
    """[(pid, argv)] of live processes whose command line holds NEEDLE."""
    out = []
    for d in os.listdir("/proc"):
        if d.isdigit() and int(d) != os.getpid():
            try:
                with open("/proc/%s/cmdline" % d, "rb") as f:
                    argv = f.read().decode(errors="replace").split("\0")
            except OSError:
                continue
            if needle in " ".join(argv) and alive(int(d)):
                out.append((int(d), argv))
    return out


def claude_of(task, seq):
    """pid of the fake claude of run SEQ of TASK (not the timeout wrapper)."""
    rd = os.path.join(STATE, "runs", "%s-%d" % (task, seq))
    hits = [p for p, a in procs(rd) if a[0].startswith("python") and a[1].endswith("/claude")]
    return hits[0] if hits else None


def journal(task, *types):
    es = api("GET", "/journal?task=" + task)["entries"]
    return [e for e in es if not types or e["type"] in types]


def events(typ):
    return [e for e in api("GET", "/events?after=0")["events"] if e["type"] == typ]
