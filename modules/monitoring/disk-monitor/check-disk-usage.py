#!/usr/bin/env python3
"""check-disk-usage.py: warn on the board when / fills up (#720, plan
wiki/plans/disk-under-70.md step 8).

  check-disk-usage.py [--path /] [--warn 70] [--urgent 80]
                      [--critical 90] [--rearm 65] [--state FILE]

One `df -P PATH` per run (a user timer runs it every 15 min).
Levels: 0 ok, 1 warn, 2 urgent, 3 critical. A card is posted only
when the level goes UP (70 -> card, 80 -> urgent card, 90 ->
critical card). The level is saved in the state file and drops back
to 0 ("re-armed") only when use falls below --rearm, so a disk that
hovers around 70% posts one card, not one every 15 min. A failed
post keeps the old level, so the next run tries again.

Cleanup at critical (#1045): the first run at or above --critical
in each arming also runs clean-claude-scratch.py (same dir,
`/usr/bin/python3 -I`, like the cleanups job; timeout 240 s, below
the 5m job limit, #2631), whether or not the card post worked. The
state file keeps "cleaned"; it clears at re-arm. A failed run is
retried on the next run. Env DISK_CLEAN_CMD replaces the command;
DISK_CLEAN_ARGS adds arguments to the default (tests).

Every run prints one line (the journal copy, in case the post fails):
  disk / 81% level 1->1 (no card)
The card body lists the 5 biggest dirs (`du -xk -d 2 PATH`, readable
ones only; this account cannot read every dir, so sizes are a floor).
Usernames are masked: own home -> ~, other homes -> /home/USER.

The card body and the journal line also give the total size of the
log archives (LOGDIR/*.xz, default /var/log, top level only), so the
90-day budget (about 2.9G, plan "Retention") is visible:
  disk / 81% level 1->1 (no card) xz 1.2G
"xz n/a" when the dir cannot be read.

Growth (#755): the state file also keeps the last 24 h of
(time, used KB) samples (one per run, at most 200). The rate is
(newest - oldest sample within the last 6 h) / hours, only when those
samples span at least 1 h; the journal line and card body then say
"growing 120 MB/h, full in about 8 h" (free space / rate). A rate
of zero or less gives "not growing" (no estimate), too little data
"growth n/a". If the estimate is under 24 h and use is at least
--rearm, the level counts as urgent even below --urgent, with the
same no-repeat rules as any other level. Old state files
({level,pct} only) load as "no samples".

Jumps (#1096): a step between two neighbour samples (over 1 GB and
over 5x the median rate of all neighbour pairs in the 6 h) is left out
of the rate and named: "jumped +3.4 GB between 03:45 and 04:15;
otherwise growing 48 MB/h, full in about 900 h". So one burst does
not read as a steady rate, and steady fast growth (all steps alike)
is still a trend.

Disk was full (#1096): the samples miss a disk that filled and freed
between two runs. Each run reads the system and the user journal
(`journalctl --system`, `--user`, JSON) from the last run's time (first
run: 15 min, at most 24 h) and counts lines with "No space left on
device", "ENOSPC" or "Errno 28". If any: ", / was full at 04:00 (12
errors, units: a.service, b.service) (card posted)" at the end of the
line, and a card "Critical: / was full at 04:00" (P1), at most one per
6 h, whatever the current %. A failed post scans the same window again
next run. Without group systemd-journal, --system exits non-zero: the
line ends ", system journal not readable" and the user journal still
counts. Env DISK_JOURNAL replaces "journalctl" (tests).

Master log (#2908, part of #1728): when the level goes up, one line
goes to tools/master-log (part resources): resource.disk at level 1
(warn, urgent), resource.disk_full at level 4 (critical); subject = the
path. When the level drops back to 0 at re-arm (use below --rearm,
old level above 0), one resource.disk_cleared line at level 1 follows
(#4027); none when the old level was already 0. Best effort: a missing
or failing master-log changes nothing. Env MASTER_LOG_CMD replaces the command (tests).

Deleted-but-open files (#4074, part of #3765): space is not freed
while a process holds a deleted file open (2026-12-27: 12 GB came
back with no file deleted, when a stray process was stopped). At or
above --warn the journal line and the card body add the top 5 holders:
"held deleted: 1.2G pid 42 python3 /tmp/x". The scan reads
PROC_ROOT/*/fd links ending in " (deleted)" (no lsof), sums the size
of each fd per pid with os.stat, and skips pids it cannot read.
Read-only: stopping a process stays a manager step (the text says
so). Env PROC_ROOT (default /proc) points tests at a fake tree.

Closed card at critical (#4086, part of #3765): a card closed while
the disk stays critical used to end the alarm (2026-12-16 to 12-29:
91% and no card, RCA 0046). The state file keeps "card" (the number
of the last card posted, parsed from the board's "Queued: #N ..."
line). At level 3 with use still at or above --critical, each run
asks `board is-open N`: exit 1 (closed) posts one new critical card;
open (0) or a failed check (3) posts nothing. A state file with no
"card" key (older runs) posts one card, which records its number;
a card whose number could not be read (0) is never re-checked.
Env DISK_OPEN_CMD replaces the check command (tests).

Env (tests): DISK_NOW (epoch seconds), DISK_LOGDIR (default /var/log), DISK_DF (df command, default "df -P"), DISK_DU (default
"du -xk -d 2"), DISK_CARD_CMD (default "ROOT/tools/board add Queued").
Exit: 0 ok (also when a card could not be posted: the line says so),
2 usage or df error.
"""
import argparse
import glob
import json
import os
import re
import shlex
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(
    os.path.dirname(os.path.realpath(__file__)))))
MAX_SAMPLES = 200
BOARD_AS = "L4 disk-monitor"
STEP_KB = 1048576  # a jump is over 1 GB between two samples ...
STEP_X = 5  # ... and over 5x the median rate (#1096)
FULL_QUIET = 6 * 3600  # one "was full" card per 6 h
SCAN_MAX = 86400  # journal scan window cap (first run: 15 min)
NAMES = {1: "", 2: "Urgent: ", 3: "Critical: "}


def die(msg):
    print(f"check-disk-usage: {msg}", file=sys.stderr)
    sys.exit(2)


def read_df(path):
    """(pct, used KB, free KB) from `df -P PATH`."""
    cmd = shlex.split(os.environ.get("DISK_DF", "df -P")) + [path]
    try:
        out = subprocess.run(cmd, capture_output=True, text=True,
                             timeout=30, check=True).stdout
        f = out.splitlines()[1].split()
        return int(f[4].rstrip("%")), int(f[2]), int(f[3])
    except (OSError, subprocess.SubprocessError, IndexError,
            ValueError) as e:
        die(f"cannot read df for {path}: {e}")


def clean_samples(raw, now):
    """Valid [t, used_kb] pairs from the last 24 h, oldest first."""
    out = []
    if isinstance(raw, list):
        for s in raw:
            try:
                t, u = float(s[0]), int(s[1])
            except (TypeError, ValueError, IndexError, KeyError):
                continue
            if now - 86400 <= t <= now:
                out.append([t, u])
    out.sort()
    return out[-MAX_SAMPLES:]


def hhmm(t):
    return time.strftime("%H:%M", time.localtime(t))


def find_steps(old):
    """Jumps between neighbour samples: |delta| over STEP_KB and over
    STEP_X times the median |rate| of all neighbour pairs (#1096)."""
    pairs = [(a, b) for a, b in zip(old, old[1:]) if b[0] > a[0]]
    rates = sorted(abs(b[1] - a[1]) / (b[0] - a[0]) for a, b in pairs)
    if len(rates) < 3:
        return []  # too few pairs to tell a jump from the trend
    med = rates[len(rates) // 2]
    return [(a, b) for a, b in pairs if abs(b[1] - a[1]) > STEP_KB
            and abs(b[1] - a[1]) / (b[0] - a[0]) > STEP_X * med]


def growth(samples, free_kb):
    """(text, hours to full or None) from samples incl. the newest.
    Jumps (find_steps) are reported on their own and left out of the
    rate, so one +3 GB step is not a steady "585 MB/h" (#1096)."""
    t1, u1 = samples[-1]
    old = [s for s in samples if t1 - s[0] <= 6 * 3600]
    hours = (t1 - old[0][0]) / 3600
    if hours < 1:
        return "growth n/a", None
    steps = find_steps(old)
    jump = sum(b[1] - a[1] for a, b in steps)
    pre = ""
    if steps:
        a, b = steps[-1]
        more = f" (+{len(steps) - 1} more)" if len(steps) > 1 else ""
        pre = (f"jumped {(b[1] - a[1]) / 1048576:+.1f} GB between "
               f"{hhmm(a[0])} and {hhmm(b[0])}{more}; otherwise ")
    mb_h = (u1 - old[0][1] - jump) / 1024 / hours
    if mb_h <= 0:
        return pre + "not growing", None
    eta = free_kb / 1024 / mb_h
    return (pre + f"growing {mb_h:.0f} MB/h, "
            f"full in about {eta:.0f} h"), eta


ENOSPC = re.compile(r"No space left on device|ENOSPC|Errno 28\b", re.I)


def scan_journal(since, until):
    """ENOSPC lines in the journal between two epoch times (#1096).
    Reads the system and the user journal separately: this account
    may not be in group systemd-journal, then --system exits non-zero
    and only the user journal counts. Returns (hits, note): hits is a
    list of (epoch, unit); note is "" or "system journal not readable".
    Env DISK_JOURNAL replaces "journalctl" (tests)."""
    base = shlex.split(os.environ.get("DISK_JOURNAL") or "journalctl")
    hits, unread = [], []
    for scope in ("--system", "--user"):
        cmd = base + [scope, "-q", "--no-pager", "-o", "json",
                      "--output-fields=MESSAGE,_SYSTEMD_UNIT,"
                      "_SYSTEMD_USER_UNIT,SYSLOG_IDENTIFIER",
                      f"--since=@{since:.0f}", f"--until=@{until:.0f}"]
        try:
            r = subprocess.run(cmd, capture_output=True, text=True,
                               timeout=120, stdin=subprocess.DEVNULL,
                               errors="replace")
        except (OSError, subprocess.TimeoutExpired):
            unread.append(scope[2:])
            continue
        if r.returncode != 0:
            unread.append(scope[2:])
            continue
        for line in r.stdout.splitlines():
            try:
                e = json.loads(line)
                msg = e.get("MESSAGE")
                if isinstance(msg, list):  # non-UTF-8: byte array
                    msg = bytes(msg).decode("utf-8", "replace")
                if not isinstance(msg, str) or not ENOSPC.search(msg):
                    continue
                t = int(e["__REALTIME_TIMESTAMP"]) / 1e6
            except (ValueError, KeyError, TypeError, AttributeError):
                continue
            unit = (e.get("_SYSTEMD_UNIT") or
                    e.get("_SYSTEMD_USER_UNIT") or
                    e.get("SYSLOG_IDENTIFIER") or "?")
            hits.append((t, str(unit)))
    note = (" and ".join(unread) + " journal not readable"
            if unread else "")
    return sorted(hits), note


def full_text(hits, path):
    units = sorted({u for _, u in hits})
    shown = ", ".join(units[:5]) + (" ..." if len(units) > 5 else "")
    return (f"{path} was full at {hhmm(hits[0][0])} "
            f"({len(hits)} errors, units: {shown})")


def snapshot_dirs():
    """Snapshot dirs: DISK_SNAP_DIR (colon list, tests) or this
    account's plus every worker home's (#1221)."""
    env = os.environ.get("DISK_SNAP_DIR")
    if env is not None:
        return [d for d in env.split(":") if d]
    sub = ".local/state/claude-setup/disk-snapshots"
    return [os.path.expanduser("~/" + sub)] + sorted(
        glob.glob("/home/*/" + sub))


def newest_snapshots():
    """One (account, newest file) per dir with snapshots (#1198,
    #1221). Workers' homes may be unreadable: those are skipped."""
    out, seen = [], set()
    for d in snapshot_dirs():
        files = sorted(glob.glob(os.path.join(d, "snapshot-*.txt")))
        if files and os.path.realpath(d) not in seen:
            seen.add(os.path.realpath(d))
            m = re.match(r"/home/([^/]+)/", d + "/")
            out.append((m.group(1) if m else "?", mask(files[-1])))
    return out


def newest_snapshot():
    """Newest file of this account's dir, or None (#1198)."""
    r = newest_snapshots()
    return r[0][1] if r else None


def post_full_card(text, args, trend):
    snaps = newest_snapshots()
    snap = ("Newest fill snapshot per account (#1198, #1221; each has "
            "an \"unaccounted: N MB\" line):\n" + "".join(
                f"    {w}: {p}\n" for w, p in snaps)
            if snaps else
            "No fill snapshot saved (disk was never at 90% at a "
            "1-min check).")
    body = (f"The journal has \"No space left on device\" (ENOSPC): "
            f"{text}.\nThe 15-min samples can miss a disk that filled "
            "and freed again between two runs.\n"
            f"Trend: {trend}.\n\nBiggest readable dirs:\n\n" +
            "".join(f"    {r}\n" for r in top_dirs(args.path)) +
            f"\n{snap}\n\nOpened by check-disk-usage.py (#1096); no new "
            "\"was full\" card for 6 h.")
    return run_card(f"Critical: {text.split(' (')[0]}", body, 3)


CLEAN_TIMEOUT = 240  # below the 5m cleanups job timeout (#2631)


def clean_cmd():
    """The critical-disk cleanup command (#2631): the scratch script,
    run like the cleanups job. DISK_CLEAN_CMD replaces it;
    DISK_CLEAN_ARGS is appended to the default (tests)."""
    if os.environ.get("DISK_CLEAN_CMD"):
        return shlex.split(os.environ["DISK_CLEAN_CMD"])
    here = os.path.dirname(os.path.realpath(__file__))
    return (["/usr/bin/python3", "-I",
             os.path.join(here, "clean-claude-scratch.py")] +
            shlex.split(os.environ.get("DISK_CLEAN_ARGS", "")))


def start_cleanup():
    """Run the cleanup; returns "started" or "failed (why)"."""
    cmd = clean_cmd()
    try:
        r = subprocess.run(cmd, capture_output=True, text=True,
                           timeout=CLEAN_TIMEOUT,
                           stdin=subprocess.DEVNULL)
    except (OSError, subprocess.TimeoutExpired) as e:
        return f"failed ({e})"
    if r.returncode != 0:
        return f"failed ({r.stderr.strip()[:100]})"
    return "started"


def mask(p):
    home = os.path.expanduser("~")
    if p == home or p.startswith(home + "/"):
        return "~" + p[len(home):]
    return re.sub(r"^/home/[^/]+", "/home/USER", p)


def top_dirs(path, n=5):
    cmd = shlex.split(os.environ.get("DISK_DU", "du -xk -d 2")) + [path]
    try:
        # du exits 1 on unreadable dirs; its stdout is still good.
        out = subprocess.run(cmd, capture_output=True, text=True,
                             timeout=120).stdout
    except subprocess.TimeoutExpired:
        return ["(du timed out after 120 s)"]
    except OSError as e:
        return [f"(du failed: {e})"]
    rows = []
    for line in out.splitlines():
        size, _, p = line.partition("\t")
        if p and os.path.normpath(p) != os.path.normpath(path) \
                and size.isdigit():
            rows.append((int(size), p))
    rows.sort(reverse=True)
    return [f"{k / 1048576:.1f}G {mask(p)}" for k, p in rows[:n]]


def log_archive_size(logdir=None):
    """Total size of LOGDIR/*.xz as "1.2G" ("n/a" if unreadable)."""
    logdir = logdir or os.environ.get("DISK_LOGDIR", "/var/log")
    total = 0
    try:
        with os.scandir(logdir) as it:
            for e in it:
                try:
                    if e.name.endswith(".xz") and e.is_file():
                        total += e.stat().st_size
                except OSError:
                    pass  # vanished or unreadable: skip it
    except OSError:
        return "n/a"
    return f"{total / 1073741824:.1f}G"


def deleted_holders(n=5):
    """Top n (bytes, pid, command, path) of deleted files that
    processes still hold open, largest first (#4074). Reads
    PROC_ROOT/PID/fd/* links ending in " (deleted)"; unreadable pids
    and fds are skipped. Same inode via two fds counts once."""
    root = os.environ.get("PROC_ROOT") or "/proc"
    rows = []
    try:
        pids = [d for d in os.listdir(root) if d.isdigit()]
    except OSError:
        return []
    for pid in pids:
        fdir = os.path.join(root, pid, "fd")
        total, path, big, seen = 0, "", -1, set()
        try:
            fds = os.listdir(fdir)
        except OSError:
            continue
        for fd in fds:
            try:
                target = os.readlink(os.path.join(fdir, fd))
                if not target.endswith(" (deleted)"):
                    continue
                st = os.stat(os.path.join(fdir, fd))
            except OSError:
                continue
            if (st.st_dev, st.st_ino) in seen:
                continue
            seen.add((st.st_dev, st.st_ino))
            if st.st_size > big:
                big, path = st.st_size, target[:-len(" (deleted)")]
            total += st.st_size
        if not seen:
            continue
        try:
            with open(os.path.join(root, pid, "comm")) as f:
                comm = f.read().strip() or "?"
        except OSError:
            comm = "?"
        rows.append((total, int(pid), comm, mask(path)))
    rows.sort(reverse=True)
    return rows[:n]


def holders_text(rows):
    """"" for no holders, else one line naming them (#4074)."""
    if not rows:
        return ""
    return ("held deleted: " + "; ".join(
        f"{b / 1073741824:.1f}G pid {p} {c} {f}"
        for b, p, c, f in rows) +
        " (a manager step: stop that process to free the space)")


def server_label():
    """#4675: the server name for card titles (default vps1); from
    SERVER_LABEL or ~/.config/claude-setup/server-label (untracked)."""
    v = os.environ.get("SERVER_LABEL", "")
    if not v:
        try:
            with open(os.path.expanduser(
                    "~/.config/claude-setup/server-label"), encoding="utf-8") as f:
                v = f.readline().strip()
        except OSError:
            pass
    return v or "vps1"


def post_card(level, pct, args, trend):
    title = f"{NAMES[level]}{server_label()} disk at {pct}%"
    held = holders_text(deleted_holders())
    body = (f"`{args.path}` is {pct}% full (card at {args.warn}%, urgent "
            f"at {args.urgent}%, critical at {args.critical}%).\n"
            f"Trend: {trend}.\n\n"
            "Biggest readable dirs:\n\n" +
            "".join(f"    {r}\n" for r in top_dirs(args.path)) +
            f"\nLog archives (*.xz): {log_archive_size()} "
            "(90-day budget about 2.9G).\n" +
            (f"\n{held}\n" if held else "") +
            "\nPlan: wiki/plans/disk-under-70.md. Opened by "
            "check-disk-usage.py (#720); no new card until it is above "
            f"the next level, or after it drops below {args.rearm}%.")
    return run_card(title, body, level)


def master_log(kind, level, path, msg):
    """#2908: one master-log line, best effort (like worker-alarm,
    lesson 2899): any failure is swallowed."""
    cmd = os.environ.get("MASTER_LOG_CMD") or os.path.join(
        ROOT, "tools", "master-log")
    try:
        subprocess.run([cmd, "add", "resources", kind, str(level), path,
                        msg[:200]], stdin=subprocess.DEVNULL,
                       stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, timeout=20)
    except Exception:  # noqa: BLE001 -- logging is best effort
        pass


def card_open(n):
    """True open, False closed, None unknown (check failed) (#4086)."""
    cmd = os.environ.get("DISK_OPEN_CMD")
    base = shlex.split(cmd) if cmd else [
        os.path.join(ROOT, "tools", "board"), "is-open"]
    try:
        r = subprocess.run(base + [str(n)], capture_output=True,
                           text=True, timeout=60,
                           stdin=subprocess.DEVNULL)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return {0: True, 1: False}.get(r.returncode)


def run_card(title, body, level):
    cmd = os.environ.get("DISK_CARD_CMD")
    base = shlex.split(cmd) if cmd else [
        os.path.join(ROOT, "tools", "board"), "add", "Queued"]
    # #1217: a disk card is about this host: local workers only
    # (every level, so the 70% warn card too: #1198); P1 only from level 2
    labels = (["--label", "P1"] if level >= 2 else []) + ["--label", "this-host"]
    try:
        r = subprocess.run(base + [title, body] + labels,
                           capture_output=True, text=True, timeout=60,
                           stdin=subprocess.DEVNULL,
                           env=dict(os.environ, BOARD_AS=BOARD_AS))
    except (OSError, subprocess.TimeoutExpired) as e:
        return f"card failed ({e})"
    if r.returncode != 0:
        return f"card failed ({r.stderr.strip()[:150]})"
    m = re.search(r"#(\d+)", r.stdout)
    LAST_CARD[0] = int(m.group(1)) if m else 0
    return "card posted"


LAST_CARD = [0]  # number of the card run_card posted last (#4086)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--path", default="/")
    ap.add_argument("--warn", type=int, default=70)
    ap.add_argument("--urgent", type=int, default=80)
    ap.add_argument("--critical", type=int, default=90)
    ap.add_argument("--rearm", type=int, default=65)
    ap.add_argument("--state", default=os.path.expanduser(
        "~/.local/state/claude-setup/disk-monitor.json"))
    a = ap.parse_args()
    if not a.rearm <= a.warn <= a.urgent <= a.critical:
        die("need --rearm <= --warn <= --urgent <= --critical")
    pct, used, free = read_df(a.path)
    t = float(os.environ.get("DISK_NOW") or time.time())
    old, raw, cleaned = 0, None, False  # first run or bad file: armed
    card = None  # number of the last card posted; None: not recorded
    scanned, full_card = None, 0.0
    try:
        with open(a.state) as f:
            st = json.load(f)
        old, raw = int(st.get("level", 0)), st.get("samples")
        cleaned = st.get("cleaned") is True
        scanned = st.get("scanned")
        if isinstance(st.get("card"), int):
            card = st["card"]
        full_card = float(st.get("full_card") or 0)
    except (OSError, ValueError, AttributeError, TypeError):
        pass
    if not isinstance(scanned, (int, float)) or \
            not t - SCAN_MAX <= scanned <= t:
        scanned = t - 900  # first run or bad value: one timer period
    samples = clean_samples(raw, t) + [[t, used]]
    trend, eta = growth(samples, free)
    now = 3 if pct >= a.critical else 2 if pct >= a.urgent \
        else 1 if pct >= a.warn else 0
    if eta is not None and eta < 24 and pct >= a.rearm:
        now = max(now, 2)
    new, note, extra = old, "no card", ""
    if pct < a.rearm:
        new = 0
        note = "re-armed" if old else "ok"
        if old:
            master_log("resource.disk_cleared", 1, a.path,
                       f"{a.path} {pct}% full, back below {a.rearm}%")
        cleaned, card = False, None
    elif now > old or (now == 3 and old == 3 and pct >= a.critical
                       and (card is None or
                            (card > 0 and card_open(card) is False))):
        if now == 3:
            master_log("resource.disk_full", 4, a.path,
                       f"{a.path} {pct}% full (critical at {a.critical}%)")
        else:
            master_log("resource.disk", 1, a.path,
                       f"{a.path} {pct}% full (level {now})")
        note = post_card(now, pct, a, trend)
        if note == "card posted":
            new, card = now, LAST_CARD[0]
    hits, jnote = scan_journal(scanned, t)
    full = ""
    if hits:
        ftext = full_text(hits, a.path)
        if t - full_card < FULL_QUIET:
            res = "no card, one sent in the last 6 h"
        else:
            res = post_full_card(ftext, a, trend)
            if res == "card posted":
                full_card = t
        full = f", {ftext} ({res})"
    if not hits or full_card == t or t - full_card < FULL_QUIET:
        scanned = t  # else the card failed: scan this window again
    if jnote:
        full += f", {jnote}"
    if pct >= a.critical and not cleaned:
        res = start_cleanup()
        cleaned = res == "started"
        extra = f", cleanup {res}"
    os.makedirs(os.path.dirname(a.state) or ".", exist_ok=True)
    tmp = a.state + ".tmp"
    with open(tmp, "w") as f:
        json.dump({"level": new, "pct": pct, "samples": samples,
                   "cleaned": cleaned, "scanned": scanned,
                   "full_card": full_card, "card": card}, f)
    os.replace(tmp, a.state)
    held = holders_text(deleted_holders()) if pct >= a.warn else ""
    if held:
        extra += ", " + held
    print(f"disk {a.path} {pct}% level {old}->{new} ({note}) "
          f"{trend}, xz {log_archive_size()}{extra}{full}")


if __name__ == "__main__":
    main()
