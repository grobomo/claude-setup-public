#!/usr/bin/env python3
"""check-manager-session.py: alarm from the server when the manager
Claude session is gone (card #304).

The GitHub check (check-heartbeat.py) only runs about twice a day in
practice, so a dead session on a live server went unnoticed for 2.5 h
(RCA claude-comms#303). This runs on the server every 5 min
(check-manager-session.timer):
- Live = some process holds the Claude lock (the same test as the
  watchdog, start-claude-work.sh: `flock -n LOCK true` fails).
- Not live: the first tick writes the time to STATE/manager-down-since.
  Down for more than DOWN_MAX_MIN (15): opens ONE issue labelled
  `claude-stuck` and saves its number in STATE/manager-down-alert.
  Later ticks of the same outage post nothing.
- Live again: comments on and closes that one issue, clears the state.
- Deliberate stops are not outages: STOP-ALL, or a PAUSE younger than
  PAUSE_MINS (60, the watchdog's own limit). They clear down-since.
Only the issue this script opened is closed (check-heartbeat's own
claude-stuck alert, for a slow queue, is left alone, and the reverse:
the body carries MARKER, which check-heartbeat skips when closing).
Env: HEARTBEAT_REPO (OWNER/REPO, from heartbeat.env), GH (gh),
CLAUDE_LOCK, STATE_DIR, DOWN_MAX_MIN, PAUSE_MINS, NOTIFY_LOGIN
(default: the repo owner; @mentioned + assigned for a phone push),
NOW (tests), BOOT_TIME (tests; default btime from /proc/stat).
"""
import fcntl, json, os, subprocess, sys, time

MARKER = "<!-- manager-session-alarm -->"
TAG = "[L4 heartbeat]"  # #434: own speaker tag (board tag L4 heartbeat)
GH = os.environ.get("GH", "gh")
REPO = os.environ.get("HEARTBEAT_REPO", "")
HOME = os.path.expanduser("~")
LOCK = os.environ.get("CLAUDE_LOCK") or f"{HOME}/.cache/claude/claude.lock"
STATE = os.environ.get("STATE_DIR") or f"{HOME}/.local/state/claude-setup"
DOWN_MAX = int(os.environ.get("DOWN_MAX_MIN", "15")) * 60
PAUSE_MAX = int(os.environ.get("PAUSE_MINS", "60")) * 60
NOW = int(os.environ.get("NOW") or time.time())
WHO = os.environ.get("NOTIFY_LOGIN", REPO.split("/")[0]).strip()
SINCE = os.path.join(STATE, "manager-down-since")
ALERT = os.path.join(STATE, "manager-down-alert")


def api(path, *args):
    out = subprocess.run([GH, "api", path, *args], check=True,
                         capture_output=True, text=True).stdout
    return json.loads(out) if out.strip() else None


def live():
    """True while another process holds the lock (watchdog's test)."""
    try:
        fd = os.open(LOCK, os.O_RDONLY)
    except FileNotFoundError:
        return False  # never created: no Claude ever took it
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return False  # we got it, so nobody holds it
    except BlockingIOError:
        return True
    finally:
        os.close(fd)  # also releases our lock at once


def boot_time():
    bt = os.environ.get("BOOT_TIME")
    if bt is not None:
        return int(bt)
    try:
        for line in open("/proc/stat"):
            if line.startswith("btime "):
                return int(line.split()[1])
    except OSError:
        pass
    return 0


def read(path):
    try:
        return int(open(path).read().strip())
    except (OSError, ValueError):
        return None


def write(path, value):
    os.makedirs(STATE, exist_ok=True)
    with open(path + ".tmp", "w") as f:
        f.write(f"{value}\n")
    os.replace(path + ".tmp", path)


def drop(path):
    try:
        os.remove(path)
    except FileNotFoundError:
        pass


def deliberate():
    """A stop the user or maintenance chose: not an outage."""
    if os.path.exists(os.path.join(STATE, "STOP-ALL")):
        return "STOP-ALL"
    p = os.path.join(STATE, "PAUSE")
    if os.path.exists(p) and NOW - os.path.getmtime(p) < PAUSE_MAX:
        return "PAUSE"
    return None


def close_alert(why):
    n = read(ALERT)
    if n is not None:
        issue = api(f"repos/{REPO}/issues/{n}")
        if issue and issue.get("state") == "open":
            api(f"repos/{REPO}/issues/{n}/comments", "-X", "POST",
                "-f", f"body={TAG} {why} Closing.")
            api(f"repos/{REPO}/issues/{n}", "-X", "PATCH", "-f", "state=closed")
            print(f"closed alert #{n}")
    drop(ALERT)  # only after the close worked: a gh error retries next tick
    drop(SINCE)


def main():
    if "/" not in REPO:
        sys.exit("check-manager-session: set HEARTBEAT_REPO=OWNER/REPO")
    if live():
        close_alert("The manager session is back.")
        print("ok: manager session live")
        return
    why = deliberate()
    if why:
        close_alert(f"Claude was stopped on purpose ({why}).")
        print(f"ok: stopped on purpose ({why})")
        return
    since = read(SINCE)
    # A down-since from before the last boot would alarm at once after a
    # reboot, before the watchdog had its chance: count from the boot.
    if since is None or since < boot_time():
        since = NOW
        write(SINCE, since)
    mins = (NOW - since) // 60
    if NOW - since <= DOWN_MAX:
        print(f"down {mins} min (limit {DOWN_MAX // 60}): waiting")
        return
    if read(ALERT) is not None:
        print(f"down {mins} min: alert #{read(ALERT)} already open")
        return
    backoff = os.path.exists(os.path.join(STATE, "ALERT-claude-work"))
    body = (f"{MARKER}\nThe server is up, but the manager Claude session has "
            f"not been running for {mins} minutes (limit {DOWN_MAX // 60}). "
            + ("The watchdog stopped restarting it (3 starts in an hour: "
               "ALERT-claude-work). " if backoff else "")
            + "Look at the session (`w`) and the watchdog log "
            "(claude-work.log). This issue closes itself when the session "
            "is back. (Sent by check-manager-session on the server.)"
            + (f" cc @{WHO}" if WHO else ""))
    a = api(f"repos/{REPO}/issues", "-X", "POST",
            "-f", f"title=Manager Claude down ({mins} min)",
            "-f", f"body={body}", "-f", "labels[]=claude-stuck",
            *(["-f", f"assignees[]={WHO}"] if WHO else []))
    write(ALERT, a["number"])
    print(f"down {mins} min: opened alert #{a['number']}")


if __name__ == "__main__":
    main()
