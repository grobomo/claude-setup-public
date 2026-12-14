#!/usr/bin/env python3
"""run-health-checks.py: run the health checks that are due (#224, #166).

One manifest (checks.conf next to this file) lists every check; one
user timer runs this script every minute. Plan:
wiki/plans/health-checks.md.

Manifest line:  NAME  EVERY  ON-FAIL  SCRIPT [ARG ...]
  EVERY    Nm or Nh (e.g. 15m, 1h, 3h, 6h)
  ON-FAIL  card (open one P1 card per failure) or log (journal only)
  SCRIPT   a file in checks/ (no "/", no shell); exit 0 = ok, else
           fail; its first output line is the short reason.

Due rule (stagger): each check owns one slot minute per period,
crc32(NAME) mod period (the next free minute if an earlier check of
the same period has it), counted in minutes since the epoch. It runs
at the first slot after its last run, so 15m checks spread over the
15 minutes, and a missed minute (timer late, box asleep) runs at the
next call instead of waiting a whole period. Never run before: wait
for the slot (no burst on install).

Each check: timeout (HEALTH_TIMEOUT, default 20 s; the whole process
group is killed), one run at a time (lock file; an overlapping run
is skipped and says so). State (HEALTH_STATE, default
~/.local/state/claude-setup/health.json) is written atomically.

Alerts only on change: ok -> fail opens one card (title "P1 health:
NAME failing"); if opening fails, it is retried next run. fail -> ok
is logged. A card is opened with HEALTH_CARD_CMD (default:
tools/board add Queued TITLE BODY --label P1).

Usage: run-health-checks.py          run what is due now
       run-health-checks.py --list   each check, period and slot
Env for tests: HEALTH_NOW (epoch seconds), HEALTH_CONF.
Exit: 0 ok, 2 manifest errors (the valid lines still ran).
"""
import fcntl, json, os, re, shlex, signal, subprocess, sys, time, zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
NAME = re.compile(r"[a-z0-9][a-z0-9-]{0,39}")
EVERY = re.compile(r"([1-9][0-9]*)([mh])")


def parse(path):
    """Return (checks, errors). A bad line is skipped, never fatal."""
    checks, errors, seen = [], [], set()
    for no, raw in enumerate(open(path).read().splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        try:
            parts = shlex.split(line)
        except ValueError as e:
            errors.append(f"line {no}: {e}")
            continue
        if len(parts) < 4:
            errors.append(f"line {no}: need NAME EVERY ON-FAIL SCRIPT")
            continue
        name, every, on_fail, script = parts[:4]
        m = EVERY.fullmatch(every)
        bad = ("bad name" if not NAME.fullmatch(name) else
               "duplicate name" if name in seen else
               "bad EVERY (Nm or Nh)" if not m else
               "bad ON-FAIL (card or log)" if on_fail not in ("card", "log") else
               "SCRIPT must be a file in checks/" if "/" in script or
               not os.path.isfile(os.path.join(os.path.dirname(path), "checks", script))
               else "")
        if bad:
            errors.append(f"line {no}: {bad}")
            continue
        seen.add(name)
        period = int(m.group(1)) * (60 if m.group(2) == "h" else 1)
        checks.append(dict(name=name, every=every, period=period,
                           slot=None, on_fail=on_fail,
                           argv=[os.path.join(os.path.dirname(path), "checks", script)]
                           + parts[4:]))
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


def due(c, now_min, last_min):
    if last_min is None:
        return now_min % c["period"] == c["slot"]
    return next_slot(c, last_min) <= now_min


def run(argv, timeout):
    """(ok, text). Kills the whole group on timeout: a shell child that
    keeps the pipe open would otherwise hang communicate()."""
    try:
        p = subprocess.Popen(argv, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                             stdin=subprocess.DEVNULL, start_new_session=True, text=True)
    except OSError as e:
        return False, f"cannot start: {e.strerror}"
    try:
        out, _ = p.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        os.killpg(p.pid, signal.SIGKILL)
        p.communicate()
        return False, f"timeout after {timeout} s"
    text = (out.strip().splitlines() or [""])[0][:200]
    return p.returncode == 0, text or f"exit {p.returncode}"


def save(path, state):
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        json.dump(state, f, indent=1, sort_keys=True)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)


def open_card(c, text):
    cmd = os.environ.get("HEALTH_CARD_CMD")
    base = shlex.split(cmd) if cmd else [os.path.join(ROOT, "tools", "board"), "add", "Queued"]
    title = f"P1 health: {c['name']} failing"
    body = (f"[claude] Health check `{c['name']}` (every {c['every']}) failed:\n\n"
            f"    {text}\n\nOpened by run-health-checks (#224). It is not "
            "opened again until the check has passed once.")
    try:
        r = subprocess.run(base + [title, body, "--label", "P1"], capture_output=True,
                           text=True, timeout=60, stdin=subprocess.DEVNULL)
    except (OSError, subprocess.TimeoutExpired) as e:
        print(f"{c['name']}: card not opened ({e}); retry next run", file=sys.stderr)
        return False
    if r.returncode != 0:
        print(f"{c['name']}: card not opened ({r.stderr.strip()[:200]}); retry next run",
              file=sys.stderr)
    return r.returncode == 0


def main(argv):
    env = os.environ.get
    conf = env("HEALTH_CONF") or os.path.join(HERE, "checks.conf")
    checks, errors = parse(conf)
    for e in errors:
        print(f"checks.conf {e} (skipped)", file=sys.stderr)
    if argv[1:] == ["--list"]:
        for c in checks:
            print(f"{c['name']:<16} every {c['every']:<4} slot {c['slot']:>3}"
                  f"  {c['on_fail']}")
        return 2 if errors else 0
    if argv[1:]:
        print(__doc__.split("\n\n")[-2], file=sys.stderr)
        return 2
    path = env("HEALTH_STATE") or os.path.expanduser(
        "~/.local/state/claude-setup/health.json")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    lock = open(path + ".lock", "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        print("previous run still going: skipped this minute")
        return 0
    try:
        state = json.load(open(path))
    except (OSError, ValueError):
        state = {}
    now = float(env("HEALTH_NOW") or time.time())
    now_min = int(now // 60)
    timeout = float(env("HEALTH_TIMEOUT") or 20)
    for c in checks:
        st = state.setdefault(c["name"], {})
        if not due(c, now_min, st.get("last_min")):
            # A card that failed to open is retried every run.
            if st.get("status") == "fail" and c["on_fail"] == "card" and not st.get("carded"):
                st["carded"] = open_card(c, st.get("text", ""))
            continue
        ok, text = run(c["argv"], timeout)
        was = st.get("status")
        st.update(last_min=now_min, status="ok" if ok else "fail", text=text)
        print(f"{c['name']}: {'ok' if ok else 'FAIL'}: {text}")
        if ok:
            if was == "fail":
                print(f"{c['name']}: recovered")
            st["carded"] = False
        elif c["on_fail"] == "card" and not st.get("carded"):
            st["carded"] = open_card(c, text)
    # Drop state of checks removed from the manifest.
    for name in set(state) - {c["name"] for c in checks}:
        del state[name]
    save(path, state)
    return 2 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
