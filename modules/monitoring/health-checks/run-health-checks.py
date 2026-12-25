#!/usr/bin/env python3
"""run-health-checks.py: run the health checks that are due (#224, #166).

One manifest (checks.conf next to this file) lists every check; one
user timer runs this script every minute. Plan:
wiki/plans/health-checks.md.

Manifest line:  NAME  EVERY  ON-FAIL  FIX  SCRIPT [ARG ...]
  EVERY    Nm or Nh (e.g. 15m, 1h, 3h, 6h)
  ON-FAIL  card (open one P1 card per failure) or log (journal only)
  FIX      - (none), restart-unit:UNIT (#245), restart-app:UNIT (#530)
           or run-timer-job (#537)
  SCRIPT   a file in checks/ (no "/", no shell); exit 0 = ok, else
           fail; its first output line is the short reason.
  ARG      passed to SCRIPT, except TIMEOUT=SECONDS (#532): the
           runner takes it as this check's timeout, a whole number
           1..900 (default 20); a bad value is a manifest error.

Due rule (stagger): each check owns one slot minute per period,
crc32(NAME) mod period (the next free minute if an earlier check of
the same period has it), counted in minutes since the epoch. It runs
at the first slot after its last run, so 15m checks spread over the
15 minutes, and a missed minute (timer late, box asleep) runs at the
next call instead of waiting a whole period. Never run before: wait
for the slot (no burst on install).

Retry (#1025): a check whose status is fail is also due 60 min after
its last run (its period if shorter) until it passes, so a fix clears
the alert within the hour, not at the next 24 h slot.

Each check: timeout (its TIMEOUT= token, else HEALTH_TIMEOUT, else
20 s; the whole process group is killed), one run at a time (lock file; an overlapping run
is skipped and says so). State (HEALTH_STATE, default
~/.local/state/claude-setup/health.json) is written atomically.

Alerts only on change: ok -> fail opens one card (title "P1 health:
NAME failing"); if opening fails, it is retried next run. fail -> ok
is logged, and its open card (number read from the add output) is moved
to Verify with `board verify N` (HEALTH_VERIFY_CMD in tests, #599). A card is opened with HEALTH_CARD_CMD (default:
tools/board add Queued TITLE BODY --label P1).
No twins (#737): the card number is kept after the move to Verify. The
next ok -> fail checks `board is-open N` (HEALTH_BOARD_CMD in tests):
open -> a comment on N (HEALTH_SAY_CMD, default tools/secretary say)
and `board move N Queued`, no new card; closed -> a new card; gh
failing -> nothing changes, retried next run. No twins after a timeout
(#865): before every add and after a failed one, an OPEN issue titled
exactly "P1 health: NAME failing" (gh issue list --label P1;
HEALTH_FIND_CMD in tests) is reused: its number kept, `board adopt N`,
no add. Lookup failing -> no add, retried next run. The secretary refusing
the comment (open ask on N, #804) -> one log line, card left as is,
no retry until the check passes and fails again.

Auto-repair (#245, plan: wiki/plans/issue-process-alignment.md): a
failed check with a FIX runs it before alerting. restart-unit:UNIT is
the only action (an allow-list, never free shell): UNIT must be a
.service file under modules/ and not on the deny list (DENY: sudo,
firewall, hardening, locks, Claude's own session units, this
runner). It acts only when the unit is failed or inactive (never
while systemd itself is starting it), when no tools/ship runs, and
at most FIX_MAX (3) times per check per hour. Steps: systemctl
--user reset-failed UNIT, restart UNIT, wait HEALTH_RECHECK (30 s),
run the check again; a second try if still failing. Clean tree guard
(#533): git status --porcelain -- modules/MODULE must be empty (HEALTH_GIT
in tests); dirty or a git error = no fix, the P1 card says why. Fixed -> one
closed card "health: NAME fixed by restart" (HEALTH_NOTE_CMD,
default tools/board add Done), so GitHub has a record and nobody is
paged. Still failing -> the normal P1 card, which says what was
tried; the secretary routes it to a Claude.

restart-app:UNIT (#530) is the twin for a unit that systemd calls
active while its port is dead (a hung app): it acts only when the unit
is active and the check failed, restarts once (no reset-failed), at
most FIX_MAX times per 24 h. Same guards otherwise (allow-list, deny
list, no ship). Cap reached -> no restart, the P1 card says so.

run-timer-job (#537, no UNIT): FIX for check timers-overdue. Starts
(systemctl --user start --no-block) the service of each overdue timer
in the check's output, once, only if the timer is listed in
timer-jobs.allow (shipped EMPTY), is in modules/, is not on DENY or
JOB_DENY (jobs that post to GitHub, back up, or touch gsu run),
its service is not active/activating, no ship runs, and under 3 starts
per check per 24 h. It never counts as fixed: the P1 card still opens
and says what was started; the next check run closes the loop.

RCA after every fix (#523): each auto-fix run gets an id
CHECK-YYYYMMDD-HHMM (UTC), saved in health.json under the check
("fix_ids"), and queues a secretary item "write RCA for auto-fix ID"
(HEALTH_QUEUE_CMD, default tools/secretary add-local alert). The check
rca-missing fails when an id is over 24 h old with no wiki/rca page
carrying the line "Auto-fix: ID".

Usage: run-health-checks.py             run what is due now
       run-health-checks.py --list      each check, period and slot
       run-health-checks.py --run NAME  run NAME now (same lock: waits
                                        for a timer pass); only its
                                        entry in health.json changes
Env for tests: HEALTH_NOW (epoch seconds), HEALTH_CONF,
HEALTH_SYSTEMCTL, HEALTH_QUEUE_CMD, HEALTH_UNITS_DIR, HEALTH_RECHECK, SHIP_PROC_ROOT,
HEALTH_FIND_CMD, HEALTH_ADD_TIMEOUT (#865), MASTER_LOG_CMD (#2925).
Exit: 0 ok, 2 manifest errors (the valid lines still ran) or an
unknown --run NAME. --run NAME: 0 passed, 1 failed.
"""
import fcntl, json, os, re, shlex, signal, subprocess, sys, time, zlib
# #434: own speaker tag; board add writes it as the body prefix
BOARD_AS = "L4 health-checks"
# #2153: the claim gate (#1607) exempts only router|service voices, and
# the alert text ("failed again at ...: <check output>") looks like a
# result claim. Say with the service voice, or every re-fail alert is refused.
SAY_AS = "L4 service"

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from board_repo import board_repo, full_ref  # noqa: E402  (#768, #865)
NAME = re.compile(r"[a-z0-9][a-z0-9-]{0,39}")
EVERY = re.compile(r"([1-9][0-9]*)([mh])")
UNIT = re.compile(r"[A-Za-z0-9][A-Za-z0-9@._-]*\.service")
DENY = re.compile(r"sudo|firewall|hardening|lock|claude-work|claude-wake|"
                  r"check-manager-session|run-health-checks")
TIMEOUT = re.compile(r"TIMEOUT=(.*)")
TIMEOUT_MAX = 900  # s; above that a check belongs in its own unit (#532)
FIX_MAX = 3  # repair tries per check per rolling window (#245, #530)
FIX_WINDOW = {"restart-unit": 3600, "restart-app": 86400, "run-timer-job": 86400}
# run-timer-job (#537): never start a job that posts to GitHub, backs up
# or touches gsu run, even if someone lists it in timer-jobs.allow.
JOB_DENY = re.compile(r"post-|review|secretary|github|backup|snapshot|"
                      r"save-personal|leak-scan|fingerprints|token-inventory|"
                      r"usage-report|reflection|process-note|deploy|"
                      r"claude-work|claude-wake|office-watchdog|check-manager")
OVERDUE = re.compile(r"([A-Za-z0-9][A-Za-z0-9@._-]*\.timer) last ran")
RCA_KEEP = 30 * 86400  # keep auto-fix ids this long in health.json (#523)


def module_units(ext=".service"):
    """Unit file names shipped in modules/ (the restart allow-list)."""
    top = os.environ.get("HEALTH_UNITS_DIR") or os.path.join(ROOT, "modules")
    return {f for _, _, fs in os.walk(top) for f in fs if f.endswith(ext)}


def unit_modules(unit):
    """Top-level module dirs under modules/ that ship UNIT (usually one)."""
    top = os.environ.get("HEALTH_UNITS_DIR") or os.path.join(ROOT, "modules")
    return sorted({os.path.relpath(d, top).split(os.sep)[0]
                   for d, _, fs in os.walk(top) if unit in fs})


def tree_dirty(unit):
    """'' if modules/MODULE of UNIT has no local changes, else why not.
    Claude may be mid-edit in a dirty tree (#533, plan step 2). Fails
    closed: a git error, or a unit found in no module, is a refusal."""
    git = shlex.split(os.environ.get("HEALTH_GIT") or "git")
    mods = unit_modules(unit)
    if not mods:
        return f"not fixing {unit}: no module found for it"
    for mod in mods:
        try:
            r = subprocess.run(git + ["-C", ROOT, "status", "--porcelain",
                                      "--", f"modules/{mod}"], capture_output=True,
                               text=True, timeout=30, stdin=subprocess.DEVNULL)
        except (OSError, subprocess.TimeoutExpired):
            return f"not fixing {unit}: cannot run git status for modules/{mod}"
        if r.returncode != 0:
            return f"not fixing {unit}: git status failed for modules/{mod}"
        if r.stdout.strip():
            return f"not fixing {unit}: modules/{mod} has local changes"
    return ""


def fix_error(fix, units):
    """'' if FIX is allowed, else why not (checked at load)."""
    if fix in ("-", "run-timer-job"):
        return ""
    action, _, unit = fix.partition(":")
    if action not in ("restart-unit", "restart-app"):
        return "bad FIX (- or restart-unit:UNIT, restart-app:UNIT, run-timer-job)"
    if not UNIT.fullmatch(unit) or unit not in units:
        return "FIX unit is not a .service file in modules/"
    if DENY.search(unit):
        return "FIX unit is on the deny list"
    return ""


def timeout_error(tos):
    """'' if the TIMEOUT= tokens (0 or 1) are valid, else why not."""
    if len(tos) > 1:
        return "TIMEOUT given twice"
    if tos and not (re.fullmatch(r"[1-9][0-9]{0,2}", tos[0])
                    and int(tos[0]) <= TIMEOUT_MAX):
        return f"bad TIMEOUT (whole seconds 1..{TIMEOUT_MAX})"
    return ""


def check_timeout(c):
    """Seconds this check may run: its TIMEOUT=, else HEALTH_TIMEOUT, else 20."""
    return c["timeout"] or float(os.environ.get("HEALTH_TIMEOUT") or 20)


def parse(path):
    """Return (checks, errors). A bad line is skipped, never fatal."""
    checks, errors, seen = [], [], set()
    units = None
    for no, raw in enumerate(open(path).read().splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        try:
            parts = shlex.split(line)
        except ValueError as e:
            errors.append(f"line {no}: {e}")
            continue
        if len(parts) < 5:
            errors.append(f"line {no}: need NAME EVERY ON-FAIL FIX SCRIPT")
            continue
        name, every, on_fail, fix, script = parts[:5]
        m = EVERY.fullmatch(every)
        # #532: TIMEOUT=N in ARGS is for the runner, not the script.
        tos = [TIMEOUT.fullmatch(a).group(1) for a in parts[5:]
               if TIMEOUT.fullmatch(a)]
        args = [a for a in parts[5:] if not TIMEOUT.fullmatch(a)]
        if units is None and fix != "-":
            units = module_units()
        bad = ("bad name" if not NAME.fullmatch(name) else
               "duplicate name" if name in seen else
               "bad EVERY (Nm or Nh)" if not m else
               "bad ON-FAIL (card or log)" if on_fail not in ("card", "log") else
               "SCRIPT must be a file in checks/" if "/" in script or
               not os.path.isfile(os.path.join(os.path.dirname(path), "checks", script))
               else fix_error(fix, units) or timeout_error(tos))
        if bad:
            errors.append(f"line {no}: {bad}")
            continue
        seen.add(name)
        period = int(m.group(1)) * (60 if m.group(2) == "h" else 1)
        checks.append(dict(name=name, every=every, period=period,
                           slot=None, on_fail=on_fail, fix=fix,
                           timeout=int(tos[0]) if tos else None,
                           argv=[os.path.join(os.path.dirname(path), "checks", script)]
                           + args))
    # Stagger: start at the name's hash, then take the next minute no
    # earlier check of the same period has (two names can hash alike).
    taken = {}
    for c in checks:
        used = taken.setdefault(c["period"], set())
        s = zlib.crc32(c["name"].encode()) % c["period"]
        while s in used and len(used) < c["period"]:
            s = (s + 1) % c["period"]
        used.add(s)
        c["slot"] = s
    return checks, errors


def next_slot(c, after):
    """First minute > after that is this check's slot."""
    return after + 1 + (c["slot"] - (after + 1)) % c["period"]


RETRY_MIN = 60  # a failed check is re-run this often (#1025)


def due(c, now_min, last_min, failed=False):
    """#1025: a failed check is also due RETRY_MIN after its last run
    (capped at its own period), so a fix clears it within the hour."""
    if last_min is None:
        return now_min % c["period"] == c["slot"]
    if failed and now_min - last_min >= min(RETRY_MIN, c["period"]):
        return True
    return next_slot(c, last_min) <= now_min


def run(argv, timeout):
    """(ok, text). Kills the whole group on timeout: a shell child that
    keeps the pipe open would otherwise hang communicate()."""
    try:
        p = subprocess.Popen(argv, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                             stdin=subprocess.DEVNULL, start_new_session=True, text=True)
    except PermissionError:
        # Usually a 100644 script in git (#526): say what to fix.
        return False, f"not executable: {os.path.basename(argv[0])} (needs chmod +x)"
    except OSError as e:
        return False, f"cannot start: {e.strerror}"
    try:
        out, _ = p.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        os.killpg(p.pid, signal.SIGKILL)
        p.communicate()
        return False, f"timed out after {timeout:g} s"
    text = (out.strip().splitlines() or [""])[0][:200]
    return p.returncode == 0, text or f"exit {p.returncode}"


def save(path, state):
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        json.dump(state, f, indent=1, sort_keys=True)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)


def ship_running():
    """A tools/ship run is going (it swaps the live tree: never restart
    mid-swap). Reuses keep-working-on-stop.py's test, but strict: if
    /proc (SHIP_PROC_ROOT) or that file cannot be read, say yes, so the
    repair waits instead of guessing."""
    root = os.environ.get("SHIP_PROC_ROOT", "/proc")
    if not os.access(os.path.join(root, "uptime"), os.R_OK):
        return True
    try:
        import importlib.util
        spec = importlib.util.spec_from_file_location("kwos", os.path.join(
            ROOT, "modules", "claude", "continuous-work", "keep-working-on-stop.py"))
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        return bool(mod.ship_running())
    except Exception:
        return True


def record_fix(c, st, now):
    """#523: one id per auto-fix run, CHECK-YYYYMMDD-HHMM (UTC), kept in
    health.json (st["fix_ids"]) so check-rca-missing.py can find it.
    main() queues the "write RCA" item once the outcome is known."""
    fid = f"{c['name']}-{time.strftime('%Y%m%d-%H%M', time.gmtime(now))}"
    ids = [x for x in st.get("fix_ids", []) if x["t"] > now - RCA_KEEP]
    if fid not in [x["id"] for x in ids]:
        ids.append(dict(id=fid, t=now))
    st["fix_ids"] = ids
    st["new_fix"] = fid


def queue_rca(c, fid, fixed, note):
    """Queue a secretary item "write RCA for auto-fix ID" (the local
    queue, tools/secretary add-local). A failure only logs: the
    rca-missing check is the backstop."""
    cmd = os.environ.get("HEALTH_QUEUE_CMD")
    base = shlex.split(cmd) if cmd else [os.path.join(ROOT, "tools", "secretary"),
                                         "add-local", "alert"]
    body = (f"Auto-fix {fid}: check `{c['name']}` was auto-fixed "
            f"({'fixed' if fixed else 'NOT fixed'}: {note}). Write "
            f"wiki/rca/NNNN-short-name.md from the template in "
            f"wiki/rca/README.md, with the line `Auto-fix: {fid}`. "
            f"The rca-missing check fails 24 h after the fix without it.")
    try:
        r = subprocess.run(base + [f"write RCA for auto-fix {fid}", body],
                           capture_output=True, text=True, timeout=60,
                           stdin=subprocess.DEVNULL)
        if r.returncode == 0:
            return True
        err = r.stderr.strip()[:200]
    except (OSError, subprocess.TimeoutExpired) as e:
        err = str(e)
    print(f"{c['name']}: RCA item not queued ({err})", file=sys.stderr)
    return False


def job_allowed():
    """#537: timer names listed in timer-jobs.allow (HEALTH_JOBS_ALLOW),
    one per line, # comments. Missing file = empty = nothing allowed."""
    path = os.environ.get("HEALTH_JOBS_ALLOW") or os.path.join(HERE, "timer-jobs.allow")
    try:
        lines = open(path).read().splitlines()
    except OSError:
        return set()
    return {l.split("#")[0].strip() for l in lines if l.split("#")[0].strip()}


def run_timer_jobs(c, st, now):
    """#537: start the service of each overdue timer named in the failed
    check's text, once, if: listed in timer-jobs.allow, shipped in
    modules/, not on a deny list, service not active or activating,
    no ship running, under the cap (3 per check per 24 h). Returns a
    note for the card. Never "fixed": the next check run decides."""
    tries = [t for t in st.get("fixes", []) if t > now - FIX_WINDOW["run-timer-job"]]
    st["fixes"] = tries
    jobs = sorted(set(OVERDUE.findall(st.get("text", ""))))
    if not jobs:
        return "auto-fix: no overdue timer named in the check output"
    allow, timers, services = job_allowed(), module_units(".timer"), module_units()
    sysctl = shlex.split(os.environ.get("HEALTH_SYSTEMCTL") or "systemctl")
    started, skipped = [], []
    for timer in jobs:
        service = timer[:-len(".timer")] + ".service"
        if timer not in allow:
            skipped.append(f"{timer} not in allow-list")
        elif timer not in timers or service not in services:
            skipped.append(f"{timer} not a module timer")
        elif DENY.search(timer) or JOB_DENY.search(timer):
            skipped.append(f"{timer} on the deny list")
        elif len(tries) >= FIX_MAX:
            skipped.append(f"{timer} paused: {FIX_MAX} tries in the last 24 hours")
        elif ship_running():
            skipped.append(f"{timer} waits: a ship is running")
        else:
            try:
                state = subprocess.run(sysctl + ["--user", "show", "-p", "ActiveState",
                                                 "--value", service], capture_output=True,
                                       text=True, timeout=30).stdout.strip()
            except (OSError, subprocess.TimeoutExpired):
                skipped.append(f"{timer} cannot read state")
                continue
            if state in ("active", "activating", "reloading", ""):
                skipped.append(f"{service} is {state or 'unknown'}")
                continue
            tries.append(now)
            if "new_fix" not in st:
                record_fix(c, st, now)
            print(f"{c['name']}: auto-fix: start {service}")
            try:
                # --no-block: a long job must not hold the runner
                subprocess.run(sysctl + ["--user", "start", "--no-block", service],
                               capture_output=True, timeout=60, stdin=subprocess.DEVNULL)
                started.append(service)
            except (OSError, subprocess.TimeoutExpired):
                skipped.append(f"{service} start failed")
    note = "auto-fix: started " + (", ".join(started) or "nothing")
    return note + (" (skipped: " + "; ".join(skipped) + ")" if skipped else "")


def repair(c, st, now):
    """Try the check's FIX (at most 2 tries). Returns (fixed, note):
    note says what was done or why nothing was, for the card."""
    action, _, unit = c["fix"].partition(":")
    if action == "run-timer-job":
        return False, run_timer_jobs(c, st, now)
    app = action == "restart-app"  # #530: unit active, port dead
    window = FIX_WINDOW[action]
    span = "24 hours" if app else "hour"
    tries = [t for t in st.get("fixes", []) if t > now - window]
    st["fixes"] = tries
    sysctl = shlex.split(os.environ.get("HEALTH_SYSTEMCTL") or "systemctl")
    wait = float(os.environ.get("HEALTH_RECHECK") or 30)
    for _ in range(1 if app else 2):
        if len(tries) >= FIX_MAX:
            return False, f"auto-fix paused: {FIX_MAX} tries in the last {span}"
        if ship_running():
            return False, "auto-fix waits: a ship is running"
        why = tree_dirty(unit)
        if why:
            return False, why
        try:
            state = subprocess.run(sysctl + ["--user", "show", "-p", "ActiveState",
                                             "--value", unit], capture_output=True,
                                   text=True, timeout=30).stdout.strip()
        except (OSError, subprocess.TimeoutExpired):
            return False, f"auto-fix skipped: cannot read {unit} state"
        if state not in (("active",) if app else ("failed", "inactive")):
            return False, f"auto-fix skipped: {unit} is {state or 'unknown'}"
        tries.append(now)
        if "new_fix" not in st:
            record_fix(c, st, now)
        print(f"{c['name']}: auto-fix: restart {unit}")
        for verb in (("restart",) if app else ("reset-failed", "restart")):
            try:
                subprocess.run(sysctl + ["--user", verb, unit], capture_output=True,
                               timeout=60, stdin=subprocess.DEVNULL)
            except (OSError, subprocess.TimeoutExpired):
                pass
        time.sleep(wait)
        ok, text = run(c["argv"], check_timeout(c))
        if ok:
            return True, f"fixed by restarting {unit}"
        st["text"] = text
    return False, f"auto-fix tried: restarted {unit} {len(tries)}x in the last {span}, still failing"


def open_card(c, text, note="", fixed=False):
    env = os.environ.get
    cmd = env("HEALTH_NOTE_CMD") if fixed else env("HEALTH_CARD_CMD")
    status = "Done" if fixed else "Queued"
    base = shlex.split(cmd) if cmd else [os.path.join(ROOT, "tools", "board"), "add", status]
    if fixed:
        title = f"health: {c['name']} fixed by restart"
        body = (f"Health check `{c['name']}` failed ({text}) and was "
                f"{note} (#245). No action needed.")
        labels = ["--label", "this-host"]  # #1217: about this host
    else:
        title = f"P1 health: {c['name']} failing"
        body = (f"Health check `{c['name']}` (every {c['every']}) failed:\n\n"
                f"    {text}\n\n" + (note + ".\n\n" if note else "") +
                "Opened by run-health-checks (#224). It is not "
                "opened again until the check has passed once.")
        labels = ["--label", "P1", "--label", "this-host"]  # #1217: about this host
    try:
        r = subprocess.run(base + [title, body] + labels, capture_output=True,
                           text=True, stdin=subprocess.DEVNULL,
                           timeout=float(env("HEALTH_ADD_TIMEOUT") or 60),  # #865 tests
                           env=dict(os.environ, BOARD_AS=BOARD_AS))
    except (OSError, subprocess.TimeoutExpired) as e:
        print(f"{c['name']}: card add failed ({e})", file=sys.stderr)
        return False
    if r.returncode != 0:
        print(f"{c['name']}: card add failed ({r.stderr.strip()[:200]})", file=sys.stderr)
    if r.returncode == 0 and not fixed:
        # `board add` prints "Queued: #N TITLE" (#599): keep N so the
        # card can be moved to Verify when the check passes.
        m = re.search(r"#(\d+)", r.stdout)
        if m:
            c["card_n"] = m.group(1)
    return r.returncode == 0


def reuse_card(c, st, text):
    """#737: the check failed again and its old card (st["card_n"], kept
    after the move to Verify) is still open: comment on it and move it
    back to Queued instead of adding a twin. Returns True (reused), False
    (no open card known: add one) or None (gh failed: change nothing,
    retry next run; a twin is worse than a late alert)."""
    n = st.get("card_n")
    if not n:
        return False
    env = os.environ.get
    board = shlex.split(env("HEALTH_BOARD_CMD") or "") or [os.path.join(ROOT, "tools", "board")]
    head = shlex.split(env("HEALTH_SAY_CMD") or "") or [
        os.path.join(ROOT, "tools", "secretary"), "say"]
    say = head + ["--no-ask", "--as", SAY_AS]
    kw = dict(capture_output=True, text=True, timeout=60, stdin=subprocess.DEVNULL,
              env=dict(os.environ, BOARD_AS=BOARD_AS))
    when = time.strftime("%Y-%m-%d %H:%M UTC", time.gmtime())
    msg = f"Health check {c['name']} failed again at {when}: {text}"
    try:
        r = subprocess.run(board + ["is-open", n], **kw)
        if r.returncode == 1:  # closed or gone: the old card is no use
            st.pop("card_n", None)
            return False
        if r.returncode != 0:
            raise OSError(f"is-open exit {r.returncode}")
        ref = full_ref(n)  # #768: OWNER/NAME#N, never a bare #N (#761)
        if not ref:
            raise OSError("no board repo: set REPO= in board.env")
        r = subprocess.run(say + [ref, msg], **kw)
        if r.returncode != 0 and "would hide the open question" in r.stderr:
            # #1014 (was #804: skip and lose the alert, 142x in 24 h):
            # the card has an open ask (its ok|problem test), but the
            # check failed again, so that test is no longer true. The
            # secretary's own way to retire an ask is `say --withdraw`
            # (posts over it, hides its buttons). The alert goes out as
            # that comment; the move to Queued below takes the card out
            # of Verify. If the withdraw fails too, retry next run.
            print(f"{c['name']}: card #{n} has an open question; "
                  "withdrawing it with the alert (#1014)", file=sys.stderr)
            r = subprocess.run(head + ["--withdraw", ref, "--no-ask", "--as", SAY_AS, msg], **kw)
        if r.returncode != 0:
            raise OSError(f"comment exit {r.returncode}: {r.stderr.strip()[:100]}")
        r = subprocess.run(board + ["move", n, "Queued"], **kw)
        if r.returncode != 0:
            raise OSError(f"move exit {r.returncode}: {r.stderr.strip()[:100]}")
    except (OSError, subprocess.TimeoutExpired) as e:
        print(f"{c['name']}: card #{n} not reused ({e}); retry next run", file=sys.stderr)
        return None
    return True


def find_open_card(c):
    """#865: a `board add` that timed out may still have made the card
    (#856, #858, #859: three tries, three cards). Look for an OPEN issue
    titled exactly like this check's P1 card before every add and after
    a failed one. gh, not cards-json: the issue exists before it is on
    the board. Returns its number, "" (none) or None (lookup failed:
    the caller adds nothing; a twin is worse than a late alert)."""
    title = f"P1 health: {c['name']} failing"
    cmd = os.environ.get("HEALTH_FIND_CMD")
    repo = board_repo()
    if cmd:
        argv = shlex.split(cmd)
    elif repo:
        argv = ["gh", "issue", "list", "-R", repo, "--state", "open", "--label", "P1",
                "--json", "number,title", "--limit", "200"]
    else:
        print(f"{c['name']}: no board repo: set REPO= in board.env; retry next run",
              file=sys.stderr)
        return None
    try:
        r = subprocess.run(argv, capture_output=True, text=True, timeout=60,
                           stdin=subprocess.DEVNULL)
        if r.returncode != 0:
            raise OSError(f"exit {r.returncode}: {r.stderr.strip()[:100]}")
        rows = json.loads(r.stdout)
    except (OSError, ValueError, subprocess.TimeoutExpired) as e:
        print(f"{c['name']}: open-card lookup failed ({e}); retry next run", file=sys.stderr)
        return None
    found = sorted(int(x["number"]) for x in rows
                   if isinstance(x, dict) and x.get("title") == title
                   and str(x.get("number", "")).isdigit())
    return str(found[0]) if found else ""


def adopt_found(c, n):
    """#865: the found card may have missed the board (the add can time
    out between issue create and project add). `board adopt N` puts it
    on (no-op if it is there); best effort, the number is kept anyway."""
    board = shlex.split(os.environ.get("HEALTH_BOARD_CMD") or "") or [
        os.path.join(ROOT, "tools", "board")]
    print(f"{c['name']}: open card #{n} already exists (an earlier add timed out?);"
          " reused, no new card (#865)", file=sys.stderr)
    try:
        subprocess.run(board + ["adopt", n], capture_output=True, text=True, timeout=60,
                       stdin=subprocess.DEVNULL, env=dict(os.environ, BOARD_AS=BOARD_AS))
    except (OSError, subprocess.TimeoutExpired):
        pass


def open_p1(c, st, text, note):
    reused = reuse_card(c, st, text)
    if reused is None:
        return False
    if reused:
        st["verify_tries"] = 0
        st.pop("verified", None)
        return True
    found = find_open_card(c)
    if found is None:
        return False
    ok = bool(found)
    if found:
        adopt_found(c, found)
        c["card_n"] = found
    else:
        ok = open_card(c, text, note)
        if not ok:
            found = find_open_card(c)  # the failed add may have made it
            if found:
                adopt_found(c, found)
                c["card_n"], ok = found, True
            elif found == "":
                print(f"{c['name']}: card not opened; retry next run", file=sys.stderr)
    if ok:
        st["card_n"] = c.pop("card_n", None)  # None: card number unknown
        st["verify_tries"] = 0
        st.pop("verified", None)
    return ok


def verify_card(c, st):
    """#599: the check passes again and its P1 card is open: one
    `board verify N` (HEALTH_VERIFY_CMD in tests) posts "passed again" and
    the test steps, and moves it to Verify. A failure is retried on the
    next runs, 3 tries at most (the card may be closed by hand)."""
    n = st.get("card_n")
    if not n or st.get("verified"):
        return
    cmd = os.environ.get("HEALTH_VERIFY_CMD")
    base = shlex.split(cmd) if cmd else [os.path.join(ROOT, "tools", "board"), "verify"]
    steps = (f"Health check {c['name']} passed again. Open the card and "
             "look at the Health page in the app: it shows this check ok. "
             "Tap ok if it works, problem if not.")
    try:
        r = subprocess.run(base + [n, f"health: {c['name']} passed again",
                                   "--test-text", steps],
                           capture_output=True, text=True, timeout=60,
                           stdin=subprocess.DEVNULL,
                           env=dict(os.environ, BOARD_AS=BOARD_AS))
        err = r.stderr.strip()[:200] if r.returncode else ""
        done = r.returncode == 0
    except (OSError, subprocess.TimeoutExpired) as e:
        err, done = str(e), False
    tries = st.get("verify_tries", 0) + 1
    if done:
        # #737: keep card_n, so the next failure reuses this card.
        st["verified"] = True
        st.pop("verify_tries", None)
    elif tries >= 3:
        st.pop("card_n", None)  # probably closed by hand
        st.pop("verify_tries", None)
    else:
        st["verify_tries"] = tries
    if not done:
        print(f"{c['name']}: card #{n} not moved to Verify ({err}); try {tries} of 3",
              file=sys.stderr)


def master_log(kind, level, subject, msg):
    """#2925: one master-log line, part health (no rules file: levels cap
    at 1). Best effort: a missing or failing writer changes nothing, so
    never the exit code. MASTER_LOG_CMD overrides the writer (tests)."""
    cmd = os.environ.get("MASTER_LOG_CMD") or os.path.join(
        ROOT, "tools", "master-log")
    try:
        subprocess.run([cmd, "add", "health", kind, str(level), subject,
                        msg[:200]], stdin=subprocess.DEVNULL,
                       stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, timeout=20)
    except Exception:  # noqa: BLE001 -- logging is best effort
        pass


def run_check(c, st, path, state, now, now_min):
    """Run check c now and update its entry st: repair, card, verify.
    Used by the timer pass and by --run NAME (#1025). True = passed."""
    ok, text = run(c["argv"], check_timeout(c))
    was = st.get("status")
    st.update(last_min=now_min, status="ok" if ok else "fail", text=text)
    print(f"{c['name']}: {'ok' if ok else 'FAIL'}: {text}")
    note = ""
    if not ok and c["fix"] != "-":
        # Save first: if the state cannot be written, the hourly
        # cap would silently reset, so no repair (#224 plan).
        save(path, state)
        fixed, note = repair(c, st, now)
        print(f"{c['name']}: {note}")
        fid = st.pop("new_fix", None)
        save(path, state)
        if fid:
            queue_rca(c, fid, fixed, note)
        if fixed:
            open_card(c, text, note, fixed=True)
            ok = True
            st.update(status="ok", text=note)
        else:
            text = st["text"]
    st["note"] = note
    if ok:
        if was == "fail":
            print(f"{c['name']}: recovered")
        st["carded"] = False
        verify_card(c, st)
    elif c["on_fail"] == "card" and not st.get("carded"):
        st["carded"] = open_p1(c, st, text, note)
    if not ok:
        master_log("health.check_failed", 1, c["name"], text)
    return ok


def main(argv):
    env = os.environ.get
    conf = env("HEALTH_CONF") or os.path.join(HERE, "checks.conf")
    checks, errors = parse(conf)
    for e in errors:
        print(f"checks.conf {e} (skipped)", file=sys.stderr)
    if argv[1:] == ["--list"]:
        for c in checks:
            print(f"{c['name']:<16} every {c['every']:<4} slot {c['slot']:>3}"
                  f"  {c['on_fail']}  fix {c['fix']}"
                  f"  timeout {check_timeout(c):g} s")
        return 2 if errors else 0
    one = []
    if len(argv) == 3 and argv[1] == "--run":
        one = [c for c in checks if c["name"] == argv[2]]
        if not one:
            print(f"unknown check: {argv[2]} (see --list)", file=sys.stderr)
            return 2
    elif argv[1:]:
        print(__doc__.split("\n\n")[-1].strip(), file=sys.stderr)
        return 2
    path = env("HEALTH_STATE") or os.path.expanduser(
        "~/.local/state/claude-setup/health.json")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    lock = open(path + ".lock", "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        if not one:
            print("previous run still going: skipped this minute")
            return 0
        # --run is by hand: wait for the timer pass, then run (#1025)
        print("a timer run is going: waiting for it", file=sys.stderr)
        fcntl.flock(lock, fcntl.LOCK_EX)
    try:
        state = json.load(open(path))
    except (OSError, ValueError):
        state = {}
    now = float(env("HEALTH_NOW") or time.time())
    now_min = int(now // 60)
    if one:
        # #1025: only this check's entry changes; no cleanup of removed
        # checks and no heartbeat stamp (this is not a timer pass).
        c = one[0]
        ok = run_check(c, state.setdefault(c["name"], {}), path, state, now, now_min)
        save(path, state)
        return 0 if ok else 1
    ran = []
    for c in checks:
        st = state.setdefault(c["name"], {})
        if not due(c, now_min, st.get("last_min"), st.get("status") == "fail"):
            # A card that failed to open is retried every run.
            if st.get("status") == "fail" and c["on_fail"] == "card" and not st.get("carded"):
                st["carded"] = open_p1(c, st, st.get("text", ""), st.get("note", ""))
            elif st.get("status") == "ok":
                verify_card(c, st)  # a failed move is retried
            continue
        ran.append(run_check(c, st, path, state, now, now_min))
    if ran:  # #2925: nothing due = no line, so a quiet minute stays quiet
        bad = ran.count(False)
        master_log("health.run_done", 0, "run-health-checks",
                   f"{len(ran) - bad} passed, {bad} failed")
    # Drop state of checks removed from the manifest.
    for name in set(state) - {c["name"] for c in checks}:
        del state[name]
    save(path, state)
    # Heartbeat input (#521): send-heartbeat.sh sends this time as
    # `health-last-run`; check-heartbeat.py alarms when it gets old.
    # Written last, so a run that dies early leaves the old time.
    stamp = os.path.join(os.path.dirname(path), "health-last-run")
    with open(stamp + ".tmp", "w") as f:
        f.write(f"{int(now)}\n")
    os.replace(stamp + ".tmp", stamp)
    return 2 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
