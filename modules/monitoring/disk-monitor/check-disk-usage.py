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

Env (tests): DISK_LOGDIR (default /var/log), DISK_DF (df command, default "df -P"), DISK_DU (default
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

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(
    os.path.dirname(os.path.realpath(__file__)))))
BOARD_AS = "L4 disk-monitor"
NAMES = {1: "", 2: "Urgent: ", 3: "Critical: "}


def die(msg):
    print(f"check-disk-usage: {msg}", file=sys.stderr)
    sys.exit(2)


def used_pct(path):
    cmd = shlex.split(os.environ.get("DISK_DF", "df -P")) + [path]
    try:
        out = subprocess.run(cmd, capture_output=True, text=True,
                             timeout=30, check=True).stdout
        return int(out.splitlines()[1].split()[4].rstrip("%"))
    except (OSError, subprocess.SubprocessError, IndexError,
            ValueError) as e:
        die(f"cannot read df for {path}: {e}")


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


def post_card(level, pct, args):
    title = f"{NAMES[level]}Disk at {pct}%"
    body = (f"`{args.path}` is {pct}% full (card at {args.warn}%, urgent "
            f"at {args.urgent}%, critical at {args.critical}%).\n\n"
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
    pct = used_pct(a.path)
    try:
        with open(a.state) as f:
            old = int(json.load(f).get("level", 0))
    except (OSError, ValueError, AttributeError):
        old = 0  # first run or a bad file: armed
    now = 3 if pct >= a.critical else 2 if pct >= a.urgent \
        else 1 if pct >= a.warn else 0
    new, note = old, "no card"
    if pct < a.rearm:
        new = 0
        note = "re-armed" if old else "ok"
    elif now > old:
        note = post_card(now, pct, a)
        if note == "card posted":
            new = now
    if new != old:
        os.makedirs(os.path.dirname(a.state) or ".", exist_ok=True)
        tmp = a.state + ".tmp"
        with open(tmp, "w") as f:
            json.dump({"level": new, "pct": pct}, f)
        os.replace(tmp, a.state)
    print(f"disk {a.path} {pct}% level {old}->{new} ({note}) "
          f"xz {log_archive_size()}")


if __name__ == "__main__":
    main()
