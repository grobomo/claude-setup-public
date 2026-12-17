"""route_admission: RAM admission control for the router (#660, phase B
of #636). SHADOW MODE: the router only logs what admit() would decide
(kind "admission-shadow" in router-history.jsonl); starts still follow
the static count.

admit(meminfo, psi, oom_deltas, workers, now, cfg) -> (allow, reason)
is pure: no file, clock or environment access, so tests feed it
numbers. It allows ONE more start only if all hold:
  1. count: a worker-ok card is queued (else "no work") and running < cap
     (queued excludes running cards, so it is not compared to running, #808)
  2. learned ceiling: after an OOM, running-1 for 30 min, then +1 per
     quiet hour (learn() keeps the state)
  3. settle: SETTLE_S since the last start
  4. PSI memory "full" avg60 < psi_max and swap-in RATE (pages per
     minute, #941) < swapin_max; the rate is the pswpin delta divided
     by the minutes since the last sample (at least 1), so a long gap
     between ticks does not inflate it. The swap-in rule holds only
     if PSI "some" avg60 >= swapin_psi_min too (#945)
  4c. CPU (#735): PSI cpu "some" avg300 < cpu_psi_max (percent of time
     tasks waited for a CPU). cfg "cpu_some_avg300" = None (no
     /proc/pressure/cpu) skips the rule: RAM rules stay the guard
  5. MemAvailable - reserve - ramp-up charge >= estimate; each worker
     younger than YOUNG_S is charged (estimate - its RSS), because it
     has not grown to its peak yet
  6. the user-slice limit (memory.max - memory.current), same charge
The estimate is capped at the worker slice memory.max (worker_max_mb):
a worker cannot use more (#702).

Peaks (#702): only worker account slices count (never the manager or
other users), and a slice's memory.peak is stored only when it changed
since the last stored value, so one long run is not one sample per
tick. State from before #702 (peaks of every slice) is dropped once.
Fail-safe: no PSI, no cgroup v2 or an unreadable file -> the static
count (2), reason starts with "failsafe". A pinned number
(ROUTE_MAX_RUNNING=2, the kill switch) always wins: static count.

Reading: gather() reuses measure() of the #638 health check (PSI,
pswpin delta, oom_kill deltas per user slice from memory.events), with
its OWN state file, so the health check's deltas are not consumed.
Man pages / docs: proc_meminfo(5), kernel accounting/psi.rst,
admin-guide/cgroup-v2.rst.
"""
import importlib.util
import json
import os

STATIC = 2          # workers at once without admission control
RESERVE_MB = 300    # kept free for the OS and the manager
ESTIMATE_MB = 450   # per worker: slice MemoryHigh (more-workers.md)
PSI_MAX = 10.0      # full avg60, percent; the health check alerts at 25
SWAPIN_MAX = 200    # pswpin pages per minute (#941: was per tick)
# #945: swap-in alone is not pressure (median 1541/min, 226 of 250 trips
# had 1 GB+ free). It holds only with a PSI "some" avg60 stall at least
# this many percent; systemd-oomd also acts on PSI (man systemd-oomd.service).
SWAPIN_PSI_MIN = 1.0
CPU_PSI_MAX = 60.0  # #735: cpu some avg300, percent (live was 55-65)
SETTLE_S = 180      # between two starts
YOUNG_S = 180       # a worker this young is still growing
OOM_HOLD_S = 1800   # running-1 for this long after an OOM
QUIET_S = 3600      # then +1 per quiet hour


def parse_max(value):
    """ROUTE_MAX_RUNNING -> "auto" (only when unset) or an int. A
    number stays pinned; text that is no number pins the static count
    (the safe side)."""
    if value is None:
        return "auto"
    v = value.strip()
    return int(v) if v.isdigit() and int(v) > 0 else STATIC


def ceiling(learned, running_now, now):
    """Most workers the learned state allows, or None (no limit).
    learned = {"oom_at": epoch, "running": workers at that time}."""
    if not learned or not learned.get("oom_at"):
        return None
    base = max(1, int(learned.get("running", running_now)) - 1)
    quiet = now - learned["oom_at"] - OOM_HOLD_S
    return base if quiet < 0 else base + int(quiet // QUIET_S) + 1


def learn(learned, oom_deltas, running, now):
    """New learned state: an OOM (any slice delta > 0) now resets it."""
    if sum(max(0, d) for d in (oom_deltas or {}).values()) > 0:
        return {"oom_at": now, "running": running}
    return dict(learned or {})


def admit(meminfo, psi, oom_deltas, workers, now, cfg):
    """(allow, reason). workers: [{"rss_mb", "started"}]. cfg keys: mode
    ("auto" or int), cap, queued, static, reserve_mb, estimate_mb,
    p95_mb, psi_max, swapin_max, settle_s, young_s, last_start, learned,
    slice_headroom_mb (None = no user-slice limit)."""
    g = cfg.get
    running = len(workers)
    static = g("static", STATIC)
    mode = g("mode", "auto")
    if mode != "auto":
        return running < mode, f"pinned {mode}: running {running}"
    if meminfo is None or psi is None:
        why = "meminfo" if meminfo is None else "psi"
        return running < static, f"failsafe: no {why}, static {static}, running {running}"
    limit = g("cap", static)
    if g("queued", 0) <= 0:
        return False, "no work: no queued worker-ok card"
    if running >= limit:
        return False, f"count: running {running} >= {limit}"
    learned = learn(g("learned"), oom_deltas, running, now)
    ceil = ceiling(learned, running, now)
    if ceil is not None and running >= ceil:
        return False, f"learned ceiling {ceil}: running {running}"
    last = g("last_start")
    if last is not None and now - last < g("settle_s", SETTLE_S):
        return False, f"settle: {int(now - last)}s since last start"
    if psi["full_avg60"] >= g("psi_max", PSI_MAX):
        return False, f"psi full avg60 {psi['full_avg60']:g} >= {g('psi_max', PSI_MAX):g}"
    swin = psi.get("pswpin_per_min", psi["pswpin_delta"])
    # #945: a missing "some" number counts as a stall (the old, safe rule)
    some = psi.get("some_avg60", float("inf"))
    if swin >= g("swapin_max", SWAPIN_MAX) and some >= g("swapin_psi_min", SWAPIN_PSI_MIN):
        return False, (f"swap-in {swin} pages/min >= {g('swapin_max', SWAPIN_MAX)}"
                       f" with psi some avg60 {some:g} >= {g('swapin_psi_min', SWAPIN_PSI_MIN):g}")
    cpu = g("cpu_some_avg300")
    if cpu is not None and cpu >= g("cpu_psi_max", CPU_PSI_MAX):
        return False, f"cpu: psi some avg300 {cpu:g} >= {g('cpu_psi_max', CPU_PSI_MAX):g}"
    est = max(g("estimate_mb", ESTIMATE_MB), g("p95_mb") or 0)
    if g("worker_max_mb"):  # #702: a worker cannot use more than its MemoryMax
        est = min(est, g("worker_max_mb"))
    young = g("young_s", YOUNG_S)
    charge = sum(max(0, est - w["rss_mb"]) for w in workers if now - w["started"] < young)
    free = meminfo["avail_mb"] - g("reserve_mb", RESERVE_MB) - charge
    if free < est:
        return False, f"ram: {free} MB free after reserve and ramp-up < {est}"
    head = g("slice_headroom_mb")
    if head is not None and head - charge < est:
        return False, f"user slice: {head - charge} MB headroom < {est}"
    return True, f"ok: ram {free} MB >= {est}, running {running} < {limit}"


def held_by(allow, running, queued, accounts):
    """#662: why a waiting card did not start, for propose-add-worker.
    "no-account": RAM would admit one more but every worker account
    already runs one (only a new account helps). "gate": a card waits,
    an account is free, and admission said no. "": nothing waits."""
    if queued <= running:
        return ""
    if running >= accounts:
        return "no-account" if allow else "gate"
    return "" if allow else "gate"


def p95(samples):
    s = sorted(samples)
    return s[min(len(s) - 1, int(len(s) * 0.95))] if s else None


def _health_check():
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "modules",
                     "monitoring", "health-checks", "checks", "check-memory-pressure.py")
    spec = importlib.util.spec_from_file_location("check_memory_pressure", p)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _read_int(path):
    try:
        with open(path, encoding="ascii") as f:
            v = f.read().split()[0]
        return int(v) // 1048576 if v.isdigit() else None
    except (OSError, IndexError):
        return None


def swapin_rate(delta, prev_at, now):
    """#941: pswpin pages per minute. The delta counts since the LAST
    sample, however long ago: after a long gap (router stopped, slow
    tick) it holds hours of normal swapping, so it must be divided by
    the gap. Gaps under a minute count as a minute (5 pages in 1 s is
    not 300 per minute). No earlier time: the delta is taken as is."""
    if prev_at is None or now is None:
        return int(delta)
    return int(round(delta * 60 / max(60, now - prev_at)))


def gather(state, warn, root=None, now=None):
    """(meminfo, psi, oom_deltas, new_state, extra) from the real files
    through the #638 reader. None for a part that could not be read
    (the caller then fails safe). extra: {"peaks": {slice: MB},
    "headroom": MB}; peaks of every user slice, the caller filters."""
    hc = _health_check()
    rec, _alerts, new = hc.measure(25.0, state.get("hc", {}), warn)
    mi = {"avail_mb": rec["avail_mb"]} if "avail_mb" in rec else None
    root = root or os.environ.get("CGROUP_ROOT") or "/sys/fs/cgroup"
    v2 = os.path.exists(os.path.join(root, "cgroup.controllers"))
    ps = None
    if "psi" in rec and "pswpin_delta" in rec and v2:
        ps = {"full_avg60": rec["psi"]["full"]["avg60"],
              "some_avg60": rec["psi"].get("some", {}).get("avg60", float("inf")), "pswpin_delta": rec["pswpin_delta"],
              "pswpin_per_min": swapin_rate(rec["pswpin_delta"], state.get("swapin_at"), now)}
    deltas = {n: s.get("oom_kill", 0) + s.get("oom_group_kill", 0)
              for n, s in rec.get("slices", {}).items()}
    peaks = {n: s["peak_mb"] for n, s in rec.get("slices", {}).items() if "peak_mb" in s}
    head = None
    mx = _read_int(os.path.join(root, "user.slice", "memory.max"))
    cur = _read_int(os.path.join(root, "user.slice", "memory.current"))
    if mx is not None and cur is not None:
        head = mx - cur
    state = dict(state, hc=new)
    if now is not None and "pswpin_delta" in rec:  # the sample the next delta starts from
        state["swapin_at"] = now
    return mi, ps, deltas, state, {"peaks": peaks, "headroom": head}


def slice_rss_mb(root, uid):
    """memory.current of a worker's user slice, MB, or 0 (then the
    worker is charged in full: the safe side)."""
    return _read_int(os.path.join(root or "/sys/fs/cgroup", "user.slice",
                                  f"user-{uid}.slice", "memory.current")) or 0


PEAKS_V = 2  # #702: state version; older peaks counted every user slice


def worker_slices(names):
    """Worker account names -> {"user-UID.slice"}. A name with no local
    account (a remote worker, a typo) is skipped."""
    import pwd
    out = set()
    for n in names or ():
        try:
            out.add(f"user-{pwd.getpwnam(n).pw_uid}.slice")
        except KeyError:
            pass
    return out


def new_peaks(state, slice_peaks, workers):
    """#702: (peaks list, last-seen dict). Keeps only worker slices and
    appends a peak only when it differs from the last one stored for
    that slice (memory.peak is a high-water mark: same value = same
    run). Old state (no peaks_v) is reset with a one-line warning."""
    if state.get("peaks_v") != PEAKS_V:
        if state.get("peaks"):
            print(f"router: admission peaks reset ({len(state['peaks'])} old samples "
                  "included non-worker slices, #702)")
        state = {"peaks": [], "peak_seen": {}}
    seen = dict(state.get("peak_seen") or {})
    peaks = list(state.get("peaks") or [])
    for name, mb in sorted((slice_peaks or {}).items()):
        if name in workers and seen.get(name) != mb:
            peaks.append(mb)
            seen[name] = mb
    return peaks[-200:], seen


def worker_max_mb(root, slices):
    """Smallest numeric memory.max of the worker slices, MB, or None
    ("max" = no limit, or no file)."""
    vals = [_read_int(os.path.join(root, "user.slice", s, "memory.max")) for s in slices]
    vals = [v for v in vals if v]
    return min(vals) if vals else None


def read_cpu_psi(path):
    """#735: "some" avg300 of a PSI file (/proc/pressure/cpu,
    kernel accounting/psi.rst), or None if missing or unreadable."""
    try:
        with open(path, encoding="ascii") as f:
            for line in f:
                if line.startswith("some "):
                    kv = dict(p.split("=", 1) for p in line.split()[1:] if "=" in p)
                    return float(kv["avg300"])
    except (OSError, KeyError, ValueError):
        pass
    return None


def _load(path):
    try:
        with open(path, encoding="ascii") as f:
            v = json.load(f)
        return v if isinstance(v, dict) else {}
    except (OSError, ValueError):
        return {}


def log_oom_kill(path, now, card, worker):
    """#815: one "oom-kill" row (a run ended with exit 137) in the history,
    so tools/report-admission-shadow can compare it with the gate's
    decisions. Never raises."""
    row = {"kind": "oom-kill", "time": now, "card": card, "worker": worker}
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "a", encoding="ascii") as f:
            f.write(json.dumps(row, sort_keys=True) + "\n")
    except OSError as e:
        print(f"router: oom row not written: {e}")


def count_cap(env):
    """#816: the count ceiling. ROUTE_MAX_RUNNING_CAP wins when set;
    else the number of workers in the roster (min 1); 3 if the caller
    gave no worker list."""
    v = env.get("ROUTE_MAX_RUNNING_CAP")
    if v:
        return int(v)
    return max(1, len(env["workers"])) if env.get("workers") else 3


def shadow_tick(now, running, queued, env, root=None):
    """One shadow decision. running: [(worker, started_epoch)] of the
    running routes; queued: count of Queued worker-ok cards; env: dict
    (ROUTE_MAX_RUNNING, ROUTE_MAX_RUNNING_CAP, ROUTE_ADMISSION_STATE,
    ROUTE_HISTORY, workers: worker account names, #702). Appends one "admission-shadow" row to the history
    and returns it. Never raises: a read error is the fail-safe."""
    sp, hp = env["state_path"], env["history_path"]
    state, warn = _load(sp), []
    mode = parse_max(env.get("ROUTE_MAX_RUNNING"))
    cap = count_cap(env)
    try:
        mi, ps, deltas, state, extra = gather(state, warn, root, now)
    except Exception as e:  # noqa: BLE001 - any file shape: fail safe
        mi = ps = extra = None
        deltas = {}
        warn.append(f"{type(e).__name__}: {e}"[:100])
    root = root or os.environ.get("CGROUP_ROOT") or "/sys/fs/cgroup"
    wslices = worker_slices(env.get("workers"))
    peaks, seen = new_peaks(state, (extra or {}).get("peaks"), wslices)
    state.update(peaks=peaks, peak_seen=seen, peaks_v=PEAKS_V)
    workers = []
    for w, started in running:
        try:
            import pwd
            rss = slice_rss_mb(root, pwd.getpwnam(w).pw_uid)
        except (KeyError, ImportError):
            rss = 0
        workers.append({"rss_mb": rss, "started": started})
    last = max([state.get("last_start") or 0] + [s for _, s in running]) or None
    state["last_start"] = last
    learned = learn(state.get("learned"), deltas, len(running), now)
    state["learned"] = learned
    cfg = {"mode": mode, "cap": max(1, cap), "queued": queued, "last_start": last,
           "learned": state.get("learned"), "p95_mb": p95(peaks) if len(peaks) >= 20 else None,
           "slice_headroom_mb": (extra or {}).get("headroom"),
           "worker_max_mb": worker_max_mb(root, wslices),
           "cpu_some_avg300": read_cpu_psi(env.get("PSI_CPU") or "/proc/pressure/cpu")}
    # learned already holds this tick's OOM: admit must not count it twice
    allow, reason = admit(mi, ps, {}, workers, now, cfg)
    row = {"kind": "admission-shadow", "time": now, "allow": allow, "reason": reason,
           "running": len(running), "queued": queued, "static_allow": len(running) < STATIC,
           "mode": mode, "warn": warn, "cpu_some300": cfg["cpu_some_avg300"]}
    accounts = env.get("accounts")
    if accounts is not None:  # #662: RAM says yes, work waits, but every account is busy
        row["accounts"] = accounts
        row["held"] = held_by(allow, len(running), queued, accounts)
    if reason.startswith("failsafe") and not state.get("warned"):
        print(f"router: admission control fail-safe, static {STATIC} ({reason})")
        state["warned"] = True
    elif not reason.startswith("failsafe"):
        state["warned"] = False
    for path, text in ((sp, json.dumps(state)), (hp, None)):
        try:
            os.makedirs(os.path.dirname(path), exist_ok=True)
            if text is None:
                with open(path, "a", encoding="ascii") as f:
                    f.write(json.dumps(row, sort_keys=True) + "\n")
            else:
                with open(path + ".tmp", "w", encoding="ascii") as f:
                    f.write(text)
                os.replace(path + ".tmp", path)
        except OSError as e:
            print(f"router: admission shadow not written: {e}")
    return row
