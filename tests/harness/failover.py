#!/usr/bin/env python3
"""failover-* scenarios, part B (#2126, plan rebuild-phase-8 sections 4 and 8 card 7).

One driver, six cases: python3 -I failover.py CASE (called by scenarios/failover-*/run).
Real scripts: modules/failover/{promote,epoch-authority}, modules/restore/takeback,
modules/hub (real store, tasks, leases). No ssh, no systemd.

The one fake is the fence door of the hub: the real hub has the fence table and the
check in Store.write (#2069) but no /fence routes yet, so `hub` mode here wraps the real
Hub with GET /fence, POST /fence/promote and /fence/demote on the real fence table, the
X-Hub-Epoch header check and last_event_id in /health. Replace it when those routes land.

Helper modes (same file): hub SOCK DB (the wrapped hub), proc start|stop W SIDE,
step NAME CMD... (run CMD, then SIGKILL the caller once if FO_KILL_AT == NAME),
hubpromote W SIDE --from N --to M, stale W (alert: ping older than 35 min on the fake clock).
Each host has its own fake clock file W/SIDE.clock. HARNESS_FREEZE_CLOCK=1 stops time.
Exit 0 pass, 1 fail.
"""
import json, os, shlex, signal, sqlite3, subprocess, sys, tempfile, threading, time

ME = os.path.abspath(__file__)
PY = sys.executable
HERE = os.path.dirname(ME)
REPO = os.environ.get("REPO") or os.path.abspath(os.path.join(HERE, "..", ".."))
EA = os.path.join(REPO, "modules", "failover", "epoch-authority")
PROMOTE = os.path.join(REPO, "modules", "failover", "promote")
TAKEBACK = os.path.join(REPO, "modules", "restore", "takeback")
T0 = 1700000000
SHIP = 3          # events on main before the backup


def me(*a):
    return "%s -I %s %s" % (PY, ME, " ".join(shlex.quote(str(x)) for x in a))


# ---------------------------------------------------------------- the wrapped hub
def serve_hub(sock, db):
    sys.path.insert(0, os.path.join(REPO, "modules", "hub"))
    import hub as H, routes as R, store as S
    contract = json.load(open(H.CONTRACT))
    store = S.Store(db, H.Clock(os.environ["HUB_CLOCK_FILE"]))
    raw_write = store.write

    def write(*a, **k):
        try:
            return raw_write(*a, **k)
        except S.FencedError:           # the real check in Store.write answered
            raise R.HubError("conflict")
    store.write = write

    class FHub(H.Hub):
        def handle(self, method, path, query, headers, raw):
            c = store.w
            if path.startswith("/fence"):
                with store.lock:
                    c.execute("BEGIN IMMEDIATE")
                    try:
                        e, role = c.execute("SELECT epoch, role FROM fence WHERE id=1").fetchone()
                        out = (200, {"epoch": e, "role": role})
                        if method == "POST":
                            b = json.loads(raw or "{}")
                            if path == "/fence/promote" and b["from_epoch"] == e and b["to_epoch"] > e:
                                c.execute("UPDATE fence SET epoch=?, role='primary' WHERE id=1", (b["to_epoch"],))
                                out = (200, {"epoch": b["to_epoch"], "role": "primary"})
                            elif path == "/fence/demote":
                                c.execute("UPDATE fence SET role=? WHERE id=1", (b["to_role"],))
                                out = (200, {"epoch": e, "role": b["to_role"]})
                            else:
                                out = (409, {"error": "conflict"})
                        c.execute("COMMIT")
                    except BaseException:
                        c.execute("ROLLBACK")
                        raise
                self.die_after(method, path)
                return out
            hdr = headers.get("X-Hub-Epoch")
            if method == "POST" and hdr is not None and int(hdr) < c.execute("SELECT epoch FROM fence").fetchone()[0]:
                return 409, {"error": "conflict"}
            out = super().handle(method, path, query, headers, raw)
            if path == "/health" and out[0] == 200:       # promote's verify reads it (contract v6, not in the real hub yet)
                out = (200, dict(out[1], last_event_id=c.execute("SELECT COALESCE(MAX(id),0) FROM event").fetchone()[0]))
            self.die_after(method, path)
            return out

        def die_after(self, method, path):
            """Fault injection: the call was applied, the caller dies before it sees the answer."""
            d, mark = os.environ["FO_DIR"], os.path.join(os.environ["FO_DIR"], "killed-hub")
            if os.environ.get("FO_KILL_ON") == "%s %s" % (method, path) and not os.path.exists(mark):
                open(mark, "w").close()
                os.kill(int(open(os.path.join(d, "caller.pid")).read()), signal.SIGKILL)

    H.make_server(sock, FHub(contract, store, None, True)).serve_forever()


# ---------------------------------------------------------------- helper modes
def proc(act, w, side):
    pidf, sock = os.path.join(w, side + ".pid"), os.path.join(w, side + ".sock")
    try:
        pid = int(open(pidf).read())
        os.kill(pid, 0)
        alive = open("/proc/%d/stat" % pid).read().rsplit(")", 1)[1].split()[0] != "Z"
    except (OSError, ValueError, IndexError):
        pid, alive = 0, False
    if act == "stop":
        if alive:
            os.kill(pid, signal.SIGKILL)
            for _ in range(100):
                try:
                    os.waitpid(pid, os.WNOHANG)
                    os.kill(pid, 0)
                except OSError:
                    break
                time.sleep(0.05)
        return 0
    if alive:
        return 0
    env = dict(os.environ, HUB_CLOCK_FILE=os.path.join(w, side + ".clock"), FO_DIR=w)
    p = subprocess.Popen([PY, "-I", ME, "hub", sock, os.path.join(w, side + ".db")], env=env, start_new_session=True,
                         stdout=open(os.path.join(w, side + ".log"), "a"), stderr=subprocess.STDOUT)
    open(pidf, "w").write("%d\n" % p.pid)
    r = subprocess.run([PY, "-I", os.path.join(HERE, "waitsock.py"), sock]).returncode
    print("restored event=%d" % top(os.path.join(w, side + ".db")))
    return r


def step(name, cmd):
    rc = subprocess.run(cmd).returncode
    mark = os.path.join(os.environ["FO_DIR"], "killed-" + name)
    if os.environ.get("FO_KILL_AT") == name and not os.path.exists(mark) and (name != "epoch" or "bump" in cmd):  # epoch: die after the bump
        open(mark, "w").close()
        os.kill(os.getppid(), signal.SIGKILL)
        time.sleep(5)
    return rc


def hubpromote(w, side, frm, to):
    st, _ = call(os.path.join(w, side + ".sock"), "POST", "/fence/promote", {"from_epoch": int(frm), "to_epoch": int(to)})
    return 0 if st == 200 else 1


def stale(w):
    return 0 if now(w, "vps") - int(open(os.path.join(w, "ping")).read()) > 35 * 60 else 1


# ---------------------------------------------------------------- the world
sys.path.insert(0, HERE)
import hubclient  # noqa: E402


def call(sock, method, path, body=None, epoch=None):
    c = hubclient._Conn(sock)
    h = {"X-Agent-Token": "harness", "Content-Type": "application/json"}
    if epoch is not None:
        h["X-Hub-Epoch"] = str(epoch)
    c.request(method, path, body=None if body is None else json.dumps(body), headers=h)
    r = c.getresponse()
    raw = r.read()
    c.close()
    return r.status, (json.loads(raw) if raw else None)


def db_rows(path, sql):
    c = sqlite3.connect("file:%s?mode=ro" % path, uri=True)
    try:
        return c.execute(sql).fetchall()
    finally:
        c.close()


def top(path):
    return db_rows(path, "SELECT COALESCE(MAX(id),0) FROM event")[0][0]


def now(w, side):
    return int(open(os.path.join(w, side + ".clock")).read())


def set_clock(w, side, v):
    open(os.path.join(w, side + ".clock"), "w").write("%d\n" % v)


class Fail(Exception):
    pass


def need(ok, msg):
    if not ok:
        raise Fail(msg)


class World:
    """main hub took SHIP writes, its db was backed up to vps.db (role standby), main hub stopped or not."""

    def __init__(self, epoch0=0, vps_up=True, main_up=False):
        self.d = tempfile.mkdtemp(prefix="failover-")
        d = self.d
        for s in ("main", "vps"):
            set_clock(d, s, T0)
        open(os.path.join(d, "ping"), "w").write("%d\n" % T0)
        self.env = dict(os.environ, EPOCH_FILE=os.path.join(d, "epoch"), FO_DIR=d, PYTHONPATH="")
        self.run([PY, "-I", EA, "init", str(epoch0)])
        proc("start", d, "main")
        for k in range(SHIP):
            need(self.write("main", epoch=None)[0] == 201, "main write")
        if not main_up:
            proc("stop", d, "main")
        subprocess.run([PY, "-I", os.path.join(REPO, "modules", "hub", "backup.py"), "backup",
                        self.db("main"), self.db("vps")], check=True, capture_output=True)
        c = sqlite3.connect(self.db("vps"))
        c.execute("UPDATE fence SET role='standby', epoch=?", (epoch0,))
        c.commit()
        c.close()
        if vps_up:
            proc("start", d, "vps")

    def db(self, side):
        return os.path.join(self.d, side + ".db")

    def sock(self, side):
        return os.path.join(self.d, side + ".sock")

    def run(self, argv, **kw):
        return subprocess.run(argv, env=dict(self.env, **kw.pop("env", {})), capture_output=True, text=True, timeout=120, **kw)

    def write(self, side, epoch):
        return call(self.sock(side), "POST", "/journal", {"task": side, "type": "note", "body": {"t": now(self.d, side)}}, epoch)

    def authority(self):
        return int(self.run([PY, "-I", EA, "get"]).stdout)

    def fence(self, side):
        return tuple(db_rows(self.db(side), "SELECT epoch, role FROM fence")[0])

    def events(self, side):
        return db_rows(self.db(side), "SELECT id, at, epoch, type FROM event ORDER BY id")

    def adv(self, seconds):
        if os.environ.get("HARNESS_FREEZE_CLOCK") == "1":
            return
        for s in ("main", "vps"):
            set_clock(self.d, s, now(self.d, s) + seconds)

    def promote(self, tag="p", wait=True, extra=(), kill=None, hold=None, check="true"):
        e = dict(PROMOTE_DIR=os.path.join(self.d, tag), RESTORE_HUB="%s -I %s step restore %s -I %s proc start %s vps" % (PY, ME, PY, ME, self.d),
                 EPOCH_AUTHORITY="%s -I %s step epoch %s -I %s" % (PY, ME, PY, EA),
                 PROMOTE_CHECK_CMD="%s -I %s step check %s" % (PY, ME, check),
                 PROMOTE_FENCE_CMD="%s -I %s step fence true" % (PY, ME),
                 PROMOTE_START_CLOCK_CMD="%s -I %s step clock true" % (PY, ME),
                 PROMOTE_STOP_CLOCK_CMD="true", PROMOTE_PING_CMD="%s -I %s step announce true" % (PY, ME),
                 PROMOTE_HUB_SOCK=self.sock("vps"), PROMOTE_TOKENS=os.path.join(self.d, "tokens.json"))
        open(e["PROMOTE_TOKENS"], "w").write('{"harness": {}}')
        if kill:
            e["FO_KILL_AT" if kill in STEP_KILLS else "FO_KILL_ON"] = kill if kill in STEP_KILLS else HUB_KILLS[kill]
        if hold:
            e["EPOCH_HOLD_SECONDS"] = str(hold)
        os.makedirs(e["PROMOTE_DIR"], exist_ok=True)
        p = subprocess.Popen([PY, "-I", PROMOTE, "--go"] + list(extra), env=dict(self.env, **e), stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT, text=True)
        open(os.path.join(self.d, "caller.pid"), "w").write("%d\n" % p.pid)
        if not wait:
            return p
        out, _ = p.communicate(timeout=120)
        p.out = out
        return p

    def takeback(self, shipped=SHIP):
        d, dm = self.d, os.path.join(REPO, "modules", "deadman")
        e = dict(TAKEBACK_DIR=os.path.join(d, "tb"), TAKEBACK_INBOX=os.path.join(d, "inbox"), HUB_DB=self.db("vps"),
                 MAIN_HUB_DB=self.db("main"), RECEIVE_FAKE_DISK_PCT="10", DEADMAN_DIR=os.path.join(d, "deadman"),
                 DEADMAN_SEND_CMD="env DEADMAN_DIR=%s %s/deadman-record" % (os.path.join(d, "deadman"), dm),
                 TAKEBACK_SEND_CMD="%s -I %s" % (PY, os.path.join(REPO, "modules", "restore", "receive-backup-main")),
                 TAKEBACK_STOP_CLOCK_CMD="true", TAKEBACK_START_CLOCK_CMD="true", TAKEBACK_PING_CMD="true",
                 TAKEBACK_STOP_HUB_CMD=me("proc", "stop", d, "vps"), TAKEBACK_MAIN_STOP_CMD=me("proc", "stop", d, "main"),
                 TAKEBACK_MAIN_START_CMD=me("proc", "start", d, "main"),
                 TAKEBACK_EPOCH_CMD="%s -I %s" % (PY, EA), TAKEBACK_PROMOTE_CMD=me("hubpromote", d, "main"))
        return self.run([PY, "-I", TAKEBACK, "all", "--go", "--shipped-id", str(shipped)], env=e)

    def end_state(self, tag="p"):
        done = json.load(open(os.path.join(self.d, tag, "promote.state")))["done"]
        ev = self.events("vps")
        return (self.authority(), self.fence("vps"), len(ev), max(e[2] for e in ev), done)

    def close(self):
        for f in os.listdir(self.d):
            if f.endswith(".pid"):
                try:
                    os.kill(int(open(os.path.join(self.d, f)).read()), signal.SIGKILL)
                except (OSError, ValueError):
                    pass
        subprocess.run(["rm", "-rf", self.d])


STEP_KILLS = ["check", "fence", "epoch", "restore", "clock", "announce"]
HUB_KILLS = {"hubfence": "POST /fence/promote", "verify": "GET /health"}


def no_lower_epoch(w, side, since_epoch, label):
    """After the promotion no event has an epoch below the promoted one, and epochs never go down."""
    ev, eps = w.events(side), [e[2] for e in w.events(side)]
    need(eps == sorted(eps), "%s: event epochs go down: %s" % (label, eps))
    need(all(e[2] >= since_epoch for e in ev[SHIP:]), "%s: an event after the promotion has epoch < %d: %s" % (label, since_epoch, ev[SHIP:]))


# ---------------------------------------------------------------- cases
def double_promote():
    w = World()
    try:
        ps = [w.promote(tag=t, wait=False, hold=1) for t in "ab"]
        rcs = sorted(p.wait(timeout=60) for p in ps)
        need(rcs == [0, 4], "two promoters exited %s, want one winner (0) and one refused (4)" % rcs)
        need(any("someone else bumped" in p.stdout.read() for p in ps), "the loser was not refused by the compare-and-set")
        need(w.authority() == 1, "authority is %d, want 1 (one bump)" % w.authority())
        need(w.fence("vps") == (1, "primary"), "vps fence %s" % (w.fence("vps"),))
        need(w.write("vps", 0)[0] == 409 and w.write("vps", 1)[0] == 201, "old epoch not refused or new epoch refused")
        no_lower_epoch(w, "vps", 1, "double")
        return "one winner (exit 0), one refused (exit 4), authority 1, old epoch 409"
    finally:
        w.close()


def promote_kill():
    w = World(vps_up=False)
    try:
        need(w.promote().returncode == 0, "clean promote failed")
        clean = w.end_state()
    finally:
        w.close()
    for k in STEP_KILLS + list(HUB_KILLS):
        w = World(vps_up=False)
        try:
            p = w.promote(kill=k)
            need(p.returncode == -signal.SIGKILL, "kill at %s: promote exit %d, want it killed" % (k, p.returncode))
            p = w.promote()
            need(p.returncode == 0, "kill at %s: re-run exit %d: %s" % (k, p.returncode, p.out[-200:]))
            need(w.end_state() == clean, "kill at %s: end state %s, clean run %s" % (k, w.end_state(), clean))
            need(w.write("vps", 0)[0] == 409, "kill at %s: old epoch accepted" % k)
        finally:
            w.close()
    return "killed at each of %d steps and re-run: same end state %s" % (len(STEP_KILLS) + 2, clean[:2])


def vps_dies():
    w = World()
    try:
        need(w.promote().returncode == 0, "promote failed")
        for _ in range(3):
            need(w.write("vps", 1)[0] == 201, "write after promotion")
        proc("stop", w.d, "vps")                       # SIGKILL: no clean shutdown
        proc("start", w.d, "vps")
        need(w.fence("vps") == (1, "primary"), "fence after restart %s" % (w.fence("vps"),))
        need(len(w.events("vps")) >= SHIP + 3, "events lost: %d" % len(w.events("vps")))
        need(w.write("vps", 0)[0] == 409 and w.write("vps", 1)[0] == 201, "old epoch accepted or new refused after restart")
        p = w.promote()
        need(p.returncode == 0 and "already done" in p.out and w.authority() == 1, "re-run promote: exit %d, authority %d" % (p.returncode, w.authority()))
        no_lower_epoch(w, "vps", 1, "vps-dies")
        return "hub killed after 3 writes, restarted on its db: epoch 1 primary, %d events kept, no re-bump" % len(w.events("vps"))
    finally:
        w.close()


def rollback():
    w = World(main_up=True)                            # before VPS writes: abort, main adopts the spent epoch
    try:
        need(w.promote().returncode == 0, "promote failed")
        p = w.promote(extra=["--abort"])
        need(p.returncode == 0 and w.fence("vps") == (1, "fenced"), "abort: exit %d fence %s" % (p.returncode, w.fence("vps")))
        need(w.write("vps", 1)[0] == 409, "fenced VPS still takes writes")
        need(w.authority() == 1, "epoch went down to %d" % w.authority())
        need(hubpromote(w.d, "main", 0, 1) == 0, "main could not adopt epoch 1")
        need(w.write("main", 0)[0] == 409 and w.write("main", 1)[0] == 201, "main after adopting: old epoch accepted")
    finally:
        w.close()
    w = World()                                        # after VPS writes: takeback ships them back, bumps to 2
    try:
        need(w.promote().returncode == 0, "promote failed")
        need(w.write("vps", 1)[0] == 201 and w.write("vps", 1)[0] == 201, "VPS writes")
        need(w.promote(extra=["--abort"]).returncode == 0, "abort failed")
        r = w.takeback()
        need(r.returncode == 0, "takeback exit %d: %s" % (r.returncode, r.stdout[-300:] + r.stderr[-300:]))
        need(os.path.exists(w.db("main") + ".pre-takeback"), "old main db not kept")
        need(top(w.db("main")) == SHIP + 2 and w.authority() == 2 and w.fence("main") == (2, "primary"), "after takeback: top %d authority %d fence %s" % (top(w.db("main")), w.authority(), w.fence("main")))
        need(w.write("main", 1)[0] == 409 and w.write("main", 2)[0] == 201, "VPS-era epoch accepted by main")
        no_lower_epoch(w, "main", 1, "rollback")
        return "before VPS writes: VPS fenced, epoch stays 1, main adopts it; after: takeback ships %d events, epoch 2, old db kept" % (SHIP + 2)
    finally:
        w.close()


def clock_jump():
    w = World()
    try:
        set_clock(w.d, "vps", T0 + 86400)              # the standby clock steps a day ahead before promotion
        need(w.promote().returncode == 0, "promote failed after a clock step")
        need(w.fence("vps") == (1, "primary") and w.authority() == 1, "the clock step changed the epoch")
        st, t = call(w.sock("vps"), "POST", "/tasks", {"title": "x"})
        st2, ls = call(w.sock("vps"), "POST", "/tasks/%s/claim" % t["id"], {"ttl": 600})
        need(st == 201 and st2 == 201, "claim %s %s" % (st, st2))
        w.adv(599)
        call(w.sock("vps"), "GET", "/health")
        need(db_rows(w.db("vps"), "SELECT COUNT(*) FROM lease")[0][0] == 1, "lease expired early")
        w.adv(2)
        call(w.sock("vps"), "GET", "/health")
        need(db_rows(w.db("vps"), "SELECT COUNT(*) FROM lease")[0][0] == 0, "lease still held after its ttl")
        exp = [e for e in w.events("vps") if e[3] == "lease.expired"]
        need(len(exp) == 1 and exp[0][1] == T0 + 86400 + 601, "lease.expired at %s, want the hub clock %d" % (exp, T0 + 86400 + 601))
        set_clock(w.d, "vps", T0 + 100)                # the clock steps back: the epoch fence does not read it
        need(w.write("vps", 0)[0] == 409 and w.write("vps", 1)[0] == 201, "epoch check changed with the clock")
        need(w.events("vps")[-1][1] == T0 + 100, "event time is not the hub clock")
        no_lower_epoch(w, "vps", 1, "clock-jump")
        return "clock +1d then -1d: lease ttl on the hub clock, event times from it, epoch fence unmoved"
    finally:
        w.close()


def full_cycle():
    w = World(main_up=True)
    try:
        w.adv(10 * 60)
        p = w.promote(check="%s -I %s stale %s" % (PY, ME, w.d))
        need(p.returncode == 5 and w.authority() == 0, "promote at +10 min: exit %d authority %d, want 5 and 0 (no alert yet)" % (p.returncode, w.authority()))
        proc("stop", w.d, "main")                      # the main host is down
        w.adv(30 * 60)                                 # +40 min: the ping is stale, the alert is real
        p = w.promote(check="%s -I %s stale %s" % (PY, ME, w.d))
        need(p.returncode == 0 and w.fence("vps") == (1, "primary"), "promote at +40 min: exit %d: %s" % (p.returncode, p.out[-200:]))
        need(w.write("vps", 1)[0] == 201 and w.write("vps", 1)[0] == 201, "VPS writes")
        r = w.takeback()
        need(r.returncode == 0, "takeback exit %d: %s" % (r.returncode, r.stdout[-300:] + r.stderr[-300:]))
        need(w.authority() == 2 and w.fence("main") == (2, "primary"), "authority %d, main fence %s, want 2 primary" % (w.authority(), w.fence("main")))
        need(os.path.exists(w.db("main") + ".pre-takeback") and top(w.db("main")) == SHIP + 2, "old db kept and VPS events shipped")
        need(w.write("main", 1)[0] == 409 and w.write("main", 2)[0] == 201, "the VPS-era epoch is accepted by main after takeback")
        no_lower_epoch(w, "main", 1, "full-cycle")
        return "alert at +40 min (refused at +10), promote to epoch 1, takeback to epoch 2, old db kept"
    finally:
        w.close()


CASES = {"failover-double-promote": double_promote, "failover-promote-kill": promote_kill, "failover-vps-dies": vps_dies,
         "failover-rollback": rollback, "failover-clock-jump": clock_jump, "failover-full-cycle": full_cycle}

if __name__ == "__main__":
    a = sys.argv[1:]
    if a[0] == "hub":
        serve_hub(a[1], a[2])
    elif a[0] == "proc":
        sys.exit(proc(a[1], a[2], a[3]))
    elif a[0] == "step":
        sys.exit(step(a[1], a[2:]))
    elif a[0] == "hubpromote":
        sys.exit(hubpromote(a[1], a[2], a[4], a[6]))
    elif a[0] == "stale":
        sys.exit(stale(a[1]))
    else:
        try:
            msg = CASES[a[0]]()
        except Fail as e:
            print("FAIL: %s: %s" % (a[0], e))
            sys.exit(1)
        print("ok: %s: %s" % (a[0], msg))
