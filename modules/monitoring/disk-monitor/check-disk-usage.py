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
in each arming also starts clean-claude-scratch.service (user unit,
`systemctl --user start --no-block`), whether or not the card post
worked. The state file keeps "cleaned"; it clears at re-arm. A failed
start is retried on the next run. Env DISK_CLEAN_CMD replaces the
command (tests).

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

Env (tests): DISK_NOW (epoch seconds), DISK_LOGDIR (default /var/log), DISK_DF (df command, default "df -P"), DISK_DU (default
"du -xk -d 2"), DISK_CARD_CMD (default "ROOT/tools/board add Queued").
Exit: 0 ok (also when a card could not be posted: the line says so),
2 usage or df error.
"""
import argparse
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


def growth(samples, free_kb):
    """(text, hours to full or None) from samples incl. the newest."""
    t1, u1 = samples[-1]
    old = [s for s in samples if t1 - s[0] <= 6 * 3600]
    hours = (t1 - old[0][0]) / 3600
    if hours < 1:
        return "growth n/a", None
    mb_h = (u1 - old[0][1]) / 1024 / hours
    if mb_h <= 0:
        return "not growing", None
    eta = free_kb / 1024 / mb_h
    return f"growing {mb_h:.0f} MB/h, full in about {eta:.0f} h", eta


def start_cleanup():
    """Start the cleanup service; returns "started" or "failed (why)"."""
    cmd = shlex.split(os.environ.get("DISK_CLEAN_CMD") or
                      "systemctl --user start --no-block "
                      "clean-claude-scratch.service")
    try:
        r = subprocess.run(cmd, capture_output=True, text=True,
                           timeout=30, stdin=subprocess.DEVNULL)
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


def post_card(level, pct, args, trend):
    title = f"{NAMES[level]}Disk at {pct}%"
    body = (f"`{args.path}` is {pct}% full (card at {args.warn}%, urgent "
            f"at {args.urgent}%, critical at {args.critical}%).\n"
            f"Trend: {trend}.\n\n"
            "Biggest readable dirs:\n\n" +
            "".join(f"    {r}\n" for r in top_dirs(args.path)) +
            f"\nLog archives (*.xz): {log_archive_size()} "
            "(90-day budget about 2.9G).\n"
            "\nPlan: wiki/plans/disk-under-70.md. Opened by "
            "check-disk-usage.py (#720); no new card until it is above "
            f"the next level, or after it drops below {args.rearm}%.")
    cmd = os.environ.get("DISK_CARD_CMD")
    base = shlex.split(cmd) if cmd else [
        os.path.join(ROOT, "tools", "board"), "add", "Queued"]
    labels = ["--label", "P1"] if level >= 2 else []
    try:
        r = subprocess.run(base + [title, body] + labels,
                           capture_output=True, text=True, timeout=60,
                           stdin=subprocess.DEVNULL,
                           env=dict(os.environ, BOARD_AS=BOARD_AS))
    except (OSError, subprocess.TimeoutExpired) as e:
        return f"card failed ({e})"
    if r.returncode != 0:
        return f"card failed ({r.stderr.strip()[:150]})"
    return "card posted"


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
    try:
        with open(a.state) as f:
            st = json.load(f)
        old, raw = int(st.get("level", 0)), st.get("samples")
        cleaned = st.get("cleaned") is True
    except (OSError, ValueError, AttributeError, TypeError):
        pass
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
        cleaned = False
    elif now > old:
        note = post_card(now, pct, a, trend)
        if note == "card posted":
            new = now
    if pct >= a.critical and not cleaned:
        res = start_cleanup()
        cleaned = res == "started"
        extra = f", cleanup {res}"
    os.makedirs(os.path.dirname(a.state) or ".", exist_ok=True)
    tmp = a.state + ".tmp"
    with open(tmp, "w") as f:
        json.dump({"level": new, "pct": pct, "samples": samples,
                   "cleaned": cleaned}, f)
    os.replace(tmp, a.state)
    print(f"disk {a.path} {pct}% level {old}->{new} ({note}) "
          f"{trend}, xz {log_archive_size()}{extra}")


if __name__ == "__main__":
    main()
