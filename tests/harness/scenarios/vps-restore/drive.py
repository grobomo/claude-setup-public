#!/usr/bin/env python3
"""vps-restore (#1831, plan rebuild-phase-7 step 4a). Real scripts, fake clock, no ssh.

Main: a real hub (modules/hub/hub.py, test mode, clock file) takes writes for 2 h; each
minute (one tick) the driver pings the deadman, makes an online backup (backup.py) and
pipes it to receive-backup (the VPS end). Then main is killed mid-tick. The VPS deadman
checks run each minute until the alert; restore-hub runs for real; the manual steps cost
the numbers in setup.json. Asserts: alert 36-37 min after the last ping, restored hub up
within 60 min of the alert on the fake clock, event id loss <= one tick of events,
integrity_check ok, restored hub answers /health and its newest event equals the copy's.
env from run-scenario: HUB_CLOCK_FILE REPO HARNESS_DIR. Exit 0 pass, 1 fail.
"""
import atexit, glob, hashlib, io, json, math, os, re, shutil, signal, sqlite3, subprocess, sys, tarfile, tempfile

REPO = os.environ["REPO"]
HARNESS = os.environ["HARNESS_DIR"]
CLOCK = os.environ["HUB_CLOCK_FILE"]
sys.path.insert(0, HARNESS)
import hubclient  # noqa: E402

CFG = json.load(open(os.path.join(HARNESS, "scenarios", "vps-restore", "setup.json")))
EV, MINUTES, MANUAL = CFG["events_per_tick"], CFG["main_minutes"], CFG["manual_steps_s"]
T = tempfile.mkdtemp()
pids = []


def cleanup():
    for p in pids:
        try:
            os.kill(p, signal.SIGKILL)
        except OSError:
            pass
    shutil.rmtree(T, True)


atexit.register(cleanup)
MAIN, VPS, BK, CH1, CH2 = (os.path.join(T, n) for n in ("main", "vps", "backups", "ch1", "ch2"))
for d in (MAIN, VPS, BK):
    os.makedirs(d)
SOCK, DB = os.path.join(MAIN, "hub.sock"), os.path.join(MAIN, "hub.db")
DM = os.path.join(REPO, "modules", "deadman")
ENV = dict(os.environ, DEADMAN_CLOCK_FILE=CLOCK, DEADMAN_DIR=VPS, DEADMAN_CHANNELS="file:%s,file:%s" % (CH1, CH2),
           DEADMAN_SEND_CMD="env DEADMAN_DIR=%s %s/deadman-record" % (VPS, DM), PYTHONPATH="")
RECV = dict(os.environ, RECEIVE_DIR=BK, DEADMAN_DIR=VPS, RECEIVE_CLOCK_FILE=CLOCK, RECEIVE_FAKE_DISK_PCT="10", PYTHONPATH="")


def fail(msg):
    print("FAIL: " + msg)
    sys.exit(1)


def now():
    return int(open(CLOCK).read())


def advance(seconds):
    tmp = CLOCK + ".tmp"
    open(tmp, "w").write("%d\n" % (now() + seconds))
    os.replace(tmp, CLOCK)


def alerts():
    return [len(glob.glob(os.path.join(c, "alert-*.txt"))) for c in (CH1, CH2)]


def check():
    subprocess.run(["python3", "-I", os.path.join(DM, "deadman-check")], env=ENV, capture_output=True)


def api(method, path, body=None, sock=SOCK, token="harness"):
    return hubclient.call(sock, method, path, body, token)


def last_event(sock=SOCK, token="harness"):
    """Newest event id; /events pages at 100 (#2352), so read last_id, not the page."""
    st, b = api("GET", "/events?limit=0", sock=sock, token=token)
    return b["last_id"] if st == 200 else fail("GET /events -> %s" % st)


def ship():
    """Online backup of main's db, then the receive-backup stdin format (gzip tar: db + manifest)."""
    src = os.path.join(T, "snap.db")
    if os.path.exists(src):
        os.unlink(src)
    r = subprocess.run([sys.executable, "-I", os.path.join(REPO, "modules", "hub", "backup.py"), "backup", DB, src],
                       capture_output=True, text=True)
    if r.returncode != 0:
        fail("backup.py: " + r.stderr)
    data = open(src, "rb").read()
    man = {"last_event_id": last_event(), "sha256": hashlib.sha256(data).hexdigest(), "size": len(data),
           "schema_version": 1, "hub_time": now(), "commit": COMMIT}
    tick = now()
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz") as tar:
        for name, blob in (("hub-%d.db" % tick, data), ("hub-%d.json" % tick, json.dumps(man).encode())):
            ti = tarfile.TarInfo(name)
            ti.size = len(blob)
            tar.addfile(ti, io.BytesIO(blob))
    r = subprocess.run([sys.executable, "-I", os.path.join(REPO, "modules", "restore", "receive-backup")],
                       input=buf.getvalue(), env=RECV, capture_output=True)
    if r.returncode != 0:
        fail("receive-backup refused tick %d: %s" % (tick, r.stderr.decode()[:200]))
    return man["last_event_id"]


COMMIT = subprocess.run(["git", "-C", REPO, "rev-parse", "HEAD"], capture_output=True, text=True).stdout.strip()
hub = subprocess.Popen([sys.executable, "-I", os.path.join(REPO, "modules", "hub", "hub.py"), "--socket", SOCK, "--db", DB,
                        "--test-mode"], env=dict(os.environ, HUB_CLOCK_FILE=CLOCK), stdout=open(os.path.join(T, "hub.log"), "w"),
                       stderr=subprocess.STDOUT)
pids.append(hub.pid)
if subprocess.run([sys.executable, "-I", os.path.join(HARNESS, "waitsock.py"), SOCK]).returncode != 0:
    fail("main hub did not start")

# --- 2 h on main: writes, ping, backup shipped each minute
shipped = 0
for i in range(MINUTES):
    for k in range(EV):
        st, _ = api("POST", "/journal", {"task": "t-%d" % i, "type": "note", "body": {"k": k}})
        if st != 201:
            fail("journal write -> %s" % st)
    if i < MINUTES - 1:
        subprocess.run(["python3", "-I", os.path.join(DM, "deadman-ping"), "ok"], env=ENV, capture_output=True)
        shipped = ship()
        check()
        advance(60)
if not glob.glob(os.path.join(BK, "hub-*.db")) or alerts() != [0, 0]:
    fail("before the kill: copies %d alerts %s, want copies and no alert" % (len(glob.glob(os.path.join(BK, "hub-*.db"))), alerts()))

# --- main dies in the last tick, after its writes, before the ping and the backup
main_last = last_event()
hub.kill()
hub.wait()
last_ping = json.load(open(os.path.join(VPS, "ping.json")))["at"]
lost = main_last - shipped
if lost > EV:
    fail("event id loss %d is more than one tick (%d events)" % (lost, EV))

# --- X1: the VPS alert, checked each minute
alert_at = None
for _ in range(60):
    advance(60)
    check()
    if alerts() != [0, 0]:
        alert_at = now()
        break
age = None if alert_at is None else (alert_at - last_ping) // 60
if age is None or not 35 < age <= 37:
    fail("first alert %s min after the last ping, want 36 or 37" % age)

# --- X2: restore-hub for real, plus the manual steps as configured numbers
tokens = os.path.join(T, "tokens.json")
json.dump({"restore-tok": {"agent": "restore", "role": "manager"}}, open(tokens, "w"))
state = os.path.join(T, "state")
renv = dict(os.environ, RESTORE_BACKUPS=BK, RESTORE_STATE_DIR=state, RESTORE_REPO=REPO, RESTORE_TOKENS=tokens,
            RESTORE_FAKE_DISK_PCT="10", RESTORE_MAIN_STATE_DIR=os.path.join(T, "no-main"),
            RESTORE_MAIN_SOCKET=os.path.join(T, "no-main.sock"), PYTHONPATH="")
renv.pop("HUB_CLOCK_FILE", None)
r = subprocess.run([sys.executable, "-I", os.path.join(REPO, "modules", "restore", "restore-hub")], env=renv,
                   capture_output=True, text=True, timeout=240)
for m in re.finditer(r"pid=(\d+)", r.stdout):
    pids.append(int(m.group(1)))
if r.returncode != 0:
    fail("restore-hub exit %d: %s%s" % (r.returncode, r.stdout[-900:], r.stderr[-900:]))
secs = max(float(x) for x in re.findall(r"^phase \w+ +([\d.]+)s", r.stdout, re.M))
advance(math.ceil(secs) + sum(MANUAL.values()))
took = now() - alert_at
if took > 3600:
    fail("hub up %d s after the alert, budget 3600 s" % took)
m = re.search(r"^restored event=(\d+) ", r.stdout, re.M)
got = int(m.group(1)) if m else -1
socks = glob.glob(os.path.join(state, "restore-*", "hub.sock"))
if len(socks) != 1:
    fail("want one restored hub socket, found %d" % len(socks))
st, h = api("GET", "/health", sock=socks[0], token="restore-tok")
if st != 200:
    fail("restored hub /health -> %s" % st)
top = last_event(socks[0], "restore-tok")
if not (top == got == shipped):
    fail("restored event ids differ: hub %d, restore-hub %d, last shipped %d" % (top, got, shipped))
c = sqlite3.connect("file:%s?mode=ro" % os.path.join(os.path.dirname(socks[0]), "hub.db"), uri=True)
ic = c.execute("PRAGMA integrity_check").fetchone()[0]
c.close()
if ic != "ok":
    fail("integrity_check: %s" % ic)
print("ok vps-restore: alert at %d min, hub up %d s after it (restore %.1f s + manual %d s), lost %d of %d events, integrity ok"
      % (age, took, secs, sum(MANUAL.values()), lost, EV))
