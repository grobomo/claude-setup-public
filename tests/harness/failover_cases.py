#!/usr/bin/env python3
"""Failover harness cases A (#2125, plan rebuild-phase-8 sections 2-4, part of #1728).

One file, one function per scenario: `failover_cases.py NAME`. Real parts, no ssh, no sudo:
modules/hub/hub.py (real fence table and Store.write check), backup.py, epoch-authority,
fence-self, promote (steps check, fence, epoch only), receive-backup. The fake clock file
comes from run-scenario. Hub contract v6 (#2134): "the new hub is promoted" = POST
/fence/promote on the restored copy (token "failover"), and a fenced write must answer
409 {error: stale_epoch} (#2152).
env from run-scenario: REPO HARNESS_DIR. Exit 0 pass, 1 fail.
"""
import hashlib, io, json, os, shutil, signal, sqlite3, subprocess, sys, tarfile, tempfile

REPO, HARNESS = os.environ["REPO"], os.environ["HARNESS_DIR"]
sys.path.insert(0, HARNESS)
import hubclient  # noqa: E402

PY = sys.executable
FO = os.path.join(REPO, "modules", "failover")
T = tempfile.mkdtemp()
PIDS = []
ENV = {k: v for k, v in os.environ.items() if not k.startswith(("EPOCH_", "FENCE_", "PROMOTE_", "RECEIVE_"))}


def cleanup():
    for p in PIDS:
        try:
            os.kill(p, signal.SIGKILL)
        except OSError:
            pass
    shutil.rmtree(T, True)


def fail(msg):
    print("FAIL: " + msg)
    cleanup()
    sys.exit(1)


def check(cond, msg):
    if not cond:
        fail(msg)


def sh(argv, **env):
    e = dict(ENV, **env)
    return subprocess.run(argv, env=e, capture_output=True, text=True, timeout=120)


def start_hub(name):
    sock, db = os.path.join(T, name + ".sock"), os.path.join(T, name + ".db")
    if os.path.exists(sock):
        os.unlink(sock)
    p = subprocess.Popen([PY, "-I", os.path.join(REPO, "modules", "hub", "hub.py"), "--socket", sock, "--db", db,
                          "--test-mode"], stdout=open(os.path.join(T, name + ".log"), "a"), stderr=subprocess.STDOUT)
    PIDS.append(p.pid)
    r = sh([PY, "-I", os.path.join(HARNESS, "waitsock.py"), sock])
    check(r.returncode == 0, "hub %s did not start" % name)
    return p.pid


def stop_hub(pid):
    os.kill(pid, signal.SIGKILL)
    os.waitpid(pid, 0)


def write(name, n=1):
    """Post n journal writes; return the last status."""
    return write_full(name, n)[0]


def write_full(name, n=1):
    """Post n journal writes; return the last (status, body)."""
    st = None
    for k in range(n):
        st = hubclient.call(os.path.join(T, name + ".sock"), "POST", "/journal",
                               {"task": name, "type": "note", "body": {"k": k}})
    return st


def events(name):
    c = sqlite3.connect("file:%s?mode=ro" % os.path.join(T, name + ".db"), uri=True)
    try:
        return c.execute("SELECT id, epoch FROM event ORDER BY id").fetchall()
    finally:
        c.close()


def digest(name):
    return hashlib.sha256(open(os.path.join(T, name + ".db"), "rb").read()).hexdigest()


def authority(*a, **env):
    f = os.path.join(T, "epoch")
    return sh([PY, "-I", os.path.join(FO, "epoch-authority")] + list(a), EPOCH_FILE=f, **env)


def fence_old(**env):
    """The real fence-self on the old db; the unit stops are no-ops (the case kills the hub itself)."""
    return sh([PY, "-I", os.path.join(FO, "fence-self")], FENCE_DB=os.path.join(T, "old.db"),
              FENCE_STOP_CLOCK_CMD="true", FENCE_STOP_HUB_CMD=env.get("hub_cmd", "true"))


def world(old_events=3):
    """Old hub up with events, authority at 0; returns old pid."""
    check(authority("init", "0").returncode == 0, "authority init")
    pid = start_hub("old")
    check(write("old", old_events) == 201, "old hub first writes")
    return pid


def promote_new():
    """Backup old.db to new.db, take epoch 1, start the copy, promote it with POST /fence/promote."""
    r = sh([PY, "-I", os.path.join(REPO, "modules", "hub", "backup.py"), "backup",
            os.path.join(T, "old.db"), os.path.join(T, "new.db")])
    check(r.returncode == 0, "backup.py: " + r.stderr)
    r = authority("bump", "--from", "0")
    check(r.returncode == 0 and r.stdout.strip() == "1", "bump 0 -> 1: " + r.stdout + r.stderr)
    start_hub("new")
    st, f = hubclient.call(os.path.join(T, "new.sock"), "POST", "/fence/promote",
                           {"from_epoch": 0, "to_epoch": 1}, token="failover")
    check(st == 200 and f["epoch"] == 1 and f["role"] == "primary", "POST /fence/promote: %s %s" % (st, f))


def refused(name):
    """A fenced write: 409 stale_epoch, nothing else (#2152)."""
    st, b = write_full(name)
    return st == 409 and (b or {}).get("error") == "stale_epoch"


def one_winner(old_may_write):
    """New hub takes writes; no event of the new copy has a lower epoch after the promotion."""
    top = len(events("new"))
    check(write("new") == 201, "new hub refused a write")
    after = events("new")[top:]
    check(after and all(ep == 1 for _id, ep in after), "new hub event after promotion not at epoch 1: %s" % after)
    if old_may_write:
        check(write("old") == 201, "old hub refused a write it may make")
    else:
        check(refused("old"), "old hub write not 409 stale_epoch: %s" % (write_full("old"),))


def stale_client():
    pid = world()
    promote_new()
    r = fence_old()  # the old hub is alive and its host did not stop: only the db role fences it
    check(r.returncode == 0, "fence-self: " + r.stderr)
    before = events("old")
    one_winner(False)
    check(events("old") == before, "old db gained an event after the fence")
    return "old host alive after promotion: write refused, new hub took %d events at epoch 1" % len(events("new"))


def old_returns():
    pid = world()
    promote_new()
    stop_hub(pid)
    before, d = events("old"), digest("old")
    check(fence_old().returncode == 0, "fence-self with the hub down")
    start_hub("old")  # the old host comes back with its old DB
    one_winner(False)
    check(events("old") == before and os.path.exists(os.path.join(T, "old.db")), "old db changed or lost")
    return "old hub back with its old DB (%d events, kept): writes refused, new hub is the one winner" % len(before)


def bundle(db, epoch):
    snap = os.path.join(T, "ship-%d.db" % epoch)  # a consistent copy, as ship-backup makes (not the live file)
    r = sh([PY, "-I", os.path.join(REPO, "modules", "hub", "backup.py"), "backup", db, snap])
    check(r.returncode == 0, "backup.py: " + r.stderr)
    top = int(r.stdout.split("last_event_id=")[1])
    data = open(snap, "rb").read()
    m = {"last_event_id": top, "sha256": hashlib.sha256(data).hexdigest(), "size": len(data),
         "schema_version": 1, "hub_time": 1, "commit": "abc", "epoch": epoch}
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz") as t:
        for name, b in (("hub-%d.db" % tick(epoch), data), ("hub-%d.json" % tick(epoch), json.dumps(m).encode())):
            ti = tarfile.TarInfo(name)
            ti.size = len(b)
            t.addfile(ti, io.BytesIO(b))
    return buf.getvalue()


def tick(epoch):
    return 1000 + epoch


def receive(db, epoch):
    d = os.path.join(T, "vps-backups")
    os.makedirs(d, exist_ok=True)
    return subprocess.run([PY, "-I", os.path.join(REPO, "modules", "restore", "receive-backup")], input=bundle(db, epoch),
                          env=dict(ENV, RECEIVE_DIR=d, DEADMAN_DIR=os.path.join(T, "dm"), RECEIVE_FAKE_DISK_PCT="10"),
                          capture_output=True, timeout=60)


def stored():
    d = os.path.join(T, "vps-backups")
    return sorted(n for n in os.listdir(d) if n.endswith(".db"))


def partition():
    world()
    promote_new()
    # no news of epoch 1 reaches the old hub: it is alive, still primary, and takes writes (the plan's honest limit)
    one_winner(True)
    stale = events("old")
    check(max(ep for _i, ep in stale) == 0, "old db has an event above epoch 0")
    r = receive(os.path.join(T, "new.db"), 1)
    check(r.returncode == 0, "new copy not stored by the VPS: " + r.stderr.decode()[-200:])
    r = receive(os.path.join(T, "old.db"), 0)  # the cut-off host ships its copy
    check(r.returncode == 1 and b"stale epoch" in r.stderr and stored() == ["hub-1001.db"],
          "old-epoch backup not refused: exit %d %s %s" % (r.returncode, r.stderr[-80:], stored()))
    check(fence_old().returncode == 0, "heal: fence-self")  # the link is back and the fence arrives
    check(refused("old"), "old hub write after the heal not 409 stale_epoch")
    return "partition: old hub kept writing %d events at epoch 0 (listed, never merged); its backup was refused; heal fenced it" % len(stale)


def self_fence():
    pid = world()
    promote_new()
    kill = "%s -c 'import os,signal;os.kill(%d,signal.SIGKILL)'" % (PY, pid)  # the hub unit stop
    check(fence_old(hub_cmd=kill).returncode == 0, "fence-self")
    check(not os.path.exists("/proc/%d" % pid) or open("/proc/%d/stat" % pid).read().rsplit(")", 1)[1].split()[0] == "Z",
          "fence-self did not stop the hub")
    try:
        os.waitpid(pid, 0)
    except ChildProcessError:
        pass
    start_hub("old")  # an operator or systemd restarts it
    one_winner(False)
    return "self-fence path: hub stopped, role fenced in its db, a restart refuses writes"


def promote_env(**kw):
    e = dict(ENV, PROMOTE_DIR=os.path.join(T, "promote"), EPOCH_FILE=os.path.join(T, "epoch"),
             EPOCH_AUTHORITY="%s -I %s" % (PY, os.path.join(FO, "epoch-authority")), PROMOTE_CHECK_CMD="true",
             RESTORE_HUB="false", PROMOTE_PING_CMD="true")
    e.update(kw)
    return e


def run_promote(*a, **kw):
    return subprocess.run([PY, "-I", os.path.join(FO, "promote")] + list(a), env=promote_env(**kw),
                          capture_output=True, text=True, timeout=120)


def no_fence_confirm():
    check(authority("init", "0").returncode == 0, "init")
    r = run_promote("--go", PROMOTE_FENCE_CMD="false")
    check(r.returncode == 3, "promote without confirmation exit %d, want 3: %s" % (r.returncode, r.stderr[-150:]))
    check(authority("get").stdout.strip() == "0", "the epoch moved although the old host was never confirmed off")
    done = json.load(open(os.path.join(T, "promote", "promote.state")))["done"]
    check(done == ["check"], "steps after the refusal: %s" % done)
    return "old host not confirmed off: promote exit 3, epoch still 0, only the check step ran"


def epoch_lost():
    check(authority("init", "5").returncode == 0, "init")
    open(os.path.join(T, "epoch"), "w").close()  # emptied
    for a in (("get",), ("bump", "--from", "0"), ("bump", "--from", "5")):
        r = authority(*a)
        check(r.returncode == 3, "authority %s on an empty file: exit %d, want 3" % (a, r.returncode))
    check(os.path.getsize(os.path.join(T, "epoch")) == 0, "the lost file was reset")
    r = run_promote("--go", PROMOTE_FENCE_CMD="true")
    check(r.returncode == 4, "promote with a lost epoch file: exit %d, want 4" % r.returncode)
    open(os.path.join(T, "epoch"), "w").write("5\n")  # the manager restores it by hand
    r = authority("bump", "--from", "3")
    check(r.returncode == 4 and authority("get").stdout.strip() == "5", "epoch went down or a stale bump won")
    return "epoch file emptied: get and bump exit 3, promote exit 4, file never reset, never below 5"


def late_backup():
    world()
    promote_new()
    r = receive(os.path.join(T, "new.db"), 1)
    check(r.returncode == 0, "epoch 1 copy not stored: " + r.stderr.decode()[-200:])
    r = receive(os.path.join(T, "old.db"), 0)
    check(r.returncode == 1 and b"stale epoch" in r.stderr, "late old-epoch backup accepted: exit %d" % r.returncode)
    check(stored() == ["hub-1001.db"] and os.path.exists(os.path.join(T, "vps-backups", "hub-1001.json")),
          "old copies not kept: %s" % stored())
    return "late epoch-0 backup refused, the epoch-1 copy stays"


CASES = {"failover-stale-client": stale_client, "failover-old-returns": old_returns, "failover-partition": partition,
         "failover-self-fence": self_fence, "failover-no-fence-confirm": no_fence_confirm,
         "failover-epoch-lost": epoch_lost, "failover-late-backup": late_backup}

if __name__ == "__main__":
    name = sys.argv[1]
    msg = CASES[name]()
    cleanup()
    print("ok %s: %s" % (name, msg))
