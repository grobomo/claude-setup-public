#!/usr/bin/env python3
"""main-takeback (#1851, plan rebuild-phase-7 step 5b, exit test X5). Real scripts, no ssh.

Each case is its own world: a real main hub (modules/hub/hub.py, test mode) takes
`shipped_events` writes, its db is copied to the VPS (backup.py), the VPS hub takes
`vps_events` more, then the real modules/restore/takeback runs. The service commands
are this file in "svc" mode: they really stop and start the hub processes and flip a
clock flag file; the ping is the real deadman-ping into deadman-record.
Cases: refused without --go; ship path (vps side, then main side); diverged (main wrote
past the shipped id: reported, not merged, not resumed); skip path (nothing past the
shipped id); killed mid-run then rerun -> same end state as the clean run.
env from run-scenario: HUB_CLOCK_FILE REPO HARNESS_DIR. Exit 0 pass, 1 fail.
"""
import json, os, signal, shutil, sqlite3, subprocess, sys, tempfile, threading

ME = os.path.abspath(__file__)


def alive(pid):
    try:
        return open("/proc/%d/stat" % pid).read().rsplit(")", 1)[1].split()[0] != "Z"  # a zombie is dead
    except (OSError, IndexError):
        return False


def svc(argv):
    """Fake service manager, called by takeback (no shell). Logs each call."""
    act, w = argv[0], argv[1]
    with open(os.path.join(w, "svc.log"), "a") as f:
        f.write(act + "\n")
    kill = os.environ.get("TB_KILL_AT")
    if kill == " ".join([act] + argv[2:3]) and not os.path.exists(os.path.join(w, "killed")):
        open(os.path.join(w, "killed"), "w").close()
        os.kill(os.getppid(), signal.SIGKILL)  # takeback dies mid-step
        return 0
    if act.startswith("clock-"):
        open(os.path.join(w, argv[2] + ".clock"), "w").write(act[6:])
        return 0
    side = argv[2]
    pidf = os.path.join(w, side + ".pid")
    if act == "stop":
        try:
            pid = int(open(pidf).read())
            os.kill(pid, signal.SIGTERM)
            for _ in range(100):
                if not alive(pid):
                    break
                threading.Event().wait(0.05)  # a real wait for a real process, not the fake clock
            else:
                os.kill(pid, signal.SIGKILL)
        except (OSError, ValueError):
            pass
        return 0
    try:
        if alive(int(open(pidf).read())):
            return 0  # already running: a no-op, like systemctl start
    except (OSError, ValueError):
        pass
    sock = os.path.join(w, side + ".sock")  # act == "start"
    if os.path.exists(sock):
        os.unlink(sock)
    p = subprocess.Popen([sys.executable, "-I", os.path.join(os.environ["REPO"], "modules", "hub", "hub.py"), "--socket",
                          sock, "--db", os.path.join(w, side + ".db"), "--test-mode"], start_new_session=True,
                         stdout=open(os.path.join(w, side + ".log"), "a"), stderr=subprocess.STDOUT)
    open(pidf, "w").write("%d\n" % p.pid)
    return subprocess.run([sys.executable, "-I", os.path.join(os.environ["HARNESS_DIR"], "waitsock.py"), sock]).returncode


if len(sys.argv) > 1 and sys.argv[1] == "svc":
    sys.exit(svc(sys.argv[2:]))

REPO, HARNESS = os.environ["REPO"], os.environ["HARNESS_DIR"]
sys.path.insert(0, HARNESS)
import hubclient  # noqa: E402

CFG = json.load(open(os.path.join(HARNESS, "scenarios", "main-takeback", "setup.json")))
SHIP, VEV, EXTRA = CFG["shipped_events"], CFG["vps_events"], CFG["main_extra_events"]
T = tempfile.mkdtemp()
TB = os.path.join(REPO, "modules", "restore", "takeback")


def cleanup():
    for p in subprocess.run(["sh", "-c", "cat %s/*/*.pid 2>/dev/null" % T], capture_output=True, text=True).stdout.split():
        try:
            os.kill(int(p), signal.SIGKILL)
        except (OSError, ValueError):
            pass
    shutil.rmtree(T, True)


def fail(msg):
    print("FAIL: " + msg)
    os.system("tail -n 5 %s/*/main.log" % T)
    cleanup()
    sys.exit(1)


def write(w, side, n):
    for k in range(n):
        st, _ = hubclient.call(os.path.join(w, side + ".sock"), "POST", "/journal", {"task": side, "type": "note", "body": {"k": k}})
        if st != 201:
            fail("%s journal write -> %s" % (side, st))


def top(path):
    c = sqlite3.connect("file:%s?mode=ro" % path, uri=True)
    try:
        return c.execute("SELECT COALESCE(MAX(id),0) FROM event").fetchone()[0]
    finally:
        c.close()


def up(w, side):
    try:
        return hubclient.call(os.path.join(w, side + ".sock"), "GET", "/health")[0] == 200
    except OSError:
        return False


def world(name, vps_events, main_extra):
    """main takes SHIP writes, VPS restored from that copy takes vps_events, main maybe more."""
    w = os.path.join(T, name)
    os.makedirs(w)
    run_svc = lambda *a: svc(list(a)) == 0 or fail("%s: start %s" % (name, a))  # noqa: E731
    run_svc("start", w, "main")
    write(w, "main", SHIP)
    r = subprocess.run([sys.executable, "-I", os.path.join(REPO, "modules", "hub", "backup.py"), "backup",
                        os.path.join(w, "main.db"), os.path.join(w, "vps.db")], capture_output=True, text=True)
    if r.returncode:
        fail("backup.py: " + r.stderr)
    run_svc("start", w, "vps")
    write(w, "vps", vps_events)
    write(w, "main", main_extra)  # 0, or main came back and wrote on its own (diverged)
    for s in ("vps", "main"):
        open(os.path.join(w, s + ".clock"), "w").write("start")
    os.unlink(os.path.join(w, "svc.log"))
    return w


def takeback(w, *args, **extra):
    c = "%s -I %s svc " % (sys.executable, ME)
    dm = os.path.join(REPO, "modules", "deadman")
    e = {k: v for k, v in os.environ.items() if not k.startswith(("TAKEBACK_", "SHIP_", "RECEIVE_", "DEADMAN_"))}
    e.update(TAKEBACK_DIR=os.path.join(w, "tb"), TAKEBACK_INBOX=os.path.join(w, "inbox"), HUB_DB=os.path.join(w, "vps.db"),
             MAIN_HUB_DB=os.path.join(w, "main.db"), RECEIVE_FAKE_DISK_PCT="10", PYTHONPATH="",
             TAKEBACK_SEND_CMD="%s -I %s" % (sys.executable, os.path.join(REPO, "modules", "restore", "receive-backup-main")),
             TAKEBACK_STOP_CLOCK_CMD=c + "clock-stop %s vps" % w, TAKEBACK_STOP_HUB_CMD=c + "stop %s vps" % w,
             TAKEBACK_MAIN_STOP_CMD=c + "stop %s main" % w, TAKEBACK_MAIN_START_CMD=c + "start %s main" % w,
             TAKEBACK_START_CLOCK_CMD=c + "clock-start %s main" % w, DEADMAN_DIR=os.path.join(w, "deadman"),
             DEADMAN_SEND_CMD="env DEADMAN_DIR=%s %s/deadman-record" % (os.path.join(w, "deadman"), dm),
             TAKEBACK_PING_CMD="%s -I %s/deadman-ping repair-ok" % (sys.executable, dm), **extra)
    return subprocess.run([sys.executable, "-I", TB] + list(args), env=e, capture_output=True, text=True, timeout=120)


def flag(w, side):
    return open(os.path.join(w, side + ".clock")).read()


def ping(w):
    try:
        return json.load(open(os.path.join(w, "deadman", "ping.json"))).get("state")
    except (OSError, ValueError):
        return None


def end_state(w):
    st = json.load(open(os.path.join(w, "tb", "takeback.state")))
    return (top(os.path.join(w, "main.db")), top(os.path.join(w, "main.db.pre-takeback")), st["done"], st["path"],
            up(w, "main"), up(w, "vps"), flag(w, "vps"), flag(w, "main"), ping(w))


GO = ("--go", "--shipped-id", str(SHIP))
VLAST = SHIP + VEV

# --- refused without a human go: nothing stops, nothing is written
w = world("refuse", VEV, 0)
r = takeback(w, "all", "--shipped-id", str(SHIP))
if r.returncode != 1 or "--go" not in r.stderr or not up(w, "vps") or os.path.exists(os.path.join(w, "tb", "takeback.state")):
    fail("without --go: exit %d, vps up %s, want exit 1 and nothing touched" % (r.returncode, up(w, "vps")))

# --- ship path: vps side (freeze + ship), then the main side (restore, compare, resume)
w = world("ship", VEV, 0)
r = takeback(w, "vps", *GO)
if r.returncode != 0 or "path: ship" not in r.stdout:
    fail("vps side exit %d: %s%s" % (r.returncode, r.stdout[-200:], r.stderr[-200:]))
if up(w, "vps") or flag(w, "vps") != "stop":
    fail("freeze: vps hub up %s, vps clock %s, want down and stopped" % (up(w, "vps"), flag(w, "vps")))
if not up(w, "main") or top(os.path.join(w, "main.db")) != SHIP:
    fail("vps side touched main")
r = takeback(w, "main", *GO)
if r.returncode != 0:
    fail("main side exit %d: %s%s" % (r.returncode, r.stdout[-200:], r.stderr[-200:]))
want = (VLAST, SHIP, ["freeze", "ship", "restore", "compare", "resume"], "ship", True, False, "stop", "start", "repair-ok")
got = end_state(w)
if got != want:
    fail("ship end state %s, want %s" % (got, want))
st, b = hubclient.call(os.path.join(w, "main.sock"), "GET", "/events?after=0")
if st != 200 or max(e["id"] for e in b["events"]) != VLAST:
    fail("resumed main hub /events top differs from the VPS last id %d" % VLAST)
clean = got

# --- diverged: main wrote past the shipped id; report, keep both, do not resume
w = world("diverged", VEV, EXTRA)
r = takeback(w, "all", *GO)
rep = os.path.join(w, "tb", "takeback-diverged.txt")
if r.returncode != 4 or not os.path.exists(rep) or "Nothing merged" not in open(rep).read():
    fail("diverged: exit %d, report %s, want exit 4 and a report" % (r.returncode, os.path.exists(rep)))
old, new = top(os.path.join(w, "main.db.pre-takeback")), top(os.path.join(w, "main.db"))
if old != SHIP + EXTRA or new != VLAST or up(w, "main") or ping(w) is not None or flag(w, "main") != "start":
    fail("diverged: old db %d new db %d main up %s ping %s, want %d %d down none"
         % (old, new, up(w, "main"), ping(w), SHIP + EXTRA, VLAST))

# --- skip path: no events past the shipped id; main resumes on its own db
w = world("skip", 0, 0)
r = takeback(w, "all", *GO)
if r.returncode != 0 or "path: skip" not in r.stdout:
    fail("skip: exit %d: %s" % (r.returncode, r.stderr[-200:]))
log = open(os.path.join(w, "svc.log")).read().split()
if os.path.exists(os.path.join(w, "main.db.pre-takeback")) or "stop" in log[2:] or ping(w) != "repair-ok" or up(w, "vps"):
    fail("skip: svc calls %s, ping %s; want no main stop, no renamed db, repair-ok" % (log, ping(w)))

# --- killed while stopping main (after freeze + ship), then rerun: same end state
w = world("kill", VEV, 0)
r = takeback(w, "all", *GO, TB_KILL_AT="stop main")
if r.returncode != -signal.SIGKILL:
    fail("kill: takeback was not killed (exit %d)" % r.returncode)
done = json.load(open(os.path.join(w, "tb", "takeback.state")))["done"]
if done != ["freeze", "ship"]:
    fail("kill: state after the kill %s, want freeze and ship done" % done)
r = takeback(w, "all", *GO)
if r.returncode != 0 or "step ship already done" not in r.stdout:
    fail("rerun exit %d: %s%s" % (r.returncode, r.stdout[-200:], r.stderr[-200:]))
if end_state(w) != clean:
    fail("rerun end state %s, clean run %s" % (end_state(w), clean))

cleanup()
print("ok main-takeback: refuse, ship (%d -> %d events, old db kept), diverged reported (+%d), skip, kill+rerun same end"
      % (SHIP, VLAST, EXTRA))
