#!/usr/bin/env python3
"""check-heartbeat.py: dead man's switch, run on GitHub (not the server).

Reads the open issue labelled `heartbeat` (send-heartbeat.sh updates
it every 15 min). If `last-seen-epoch` is older than MAX_AGE_MIN
(default 60): opens ONE issue labelled `server-down` (GitHub notifies
the repo owner). When it is fresh again: comments on and closes the
alert. No heartbeat issue or no time in it: exit 1 (failed run = email).
Second check, same way: `queue-last-ok-epoch` (the secretary's last good
GitHub collect) older than QUEUE_MAX_AGE_MIN (30) while the server is
alive -> one alert labelled `secretary-down`; closed when it recovers.
Third: `queue-oldest-min` (oldest item Claude has not closed) above
STUCK_MAX_MIN (120) -> one `claude-stuck` alert (hung session).
Fourth (#99): `claude-login: no`, or `claude-login-expires-epoch`
within LOGIN_WARN_DAYS (3) -> one `claude-login` alert.
Fifth (#521): `health-last-run` (run-health-checks.py's last run) older
than HEALTH_MAX_AGE_MIN (10) while the server is alive -> one
`health-down` alert; a missing field or `none` (old sender, runner not
installed) is no alarm.
Env: REPO or GITHUB_REPOSITORY, MAX_AGE_MIN, GH (default gh), NOW (tests),
NOTIFY_LOGIN (optional: @mentioned and assigned, so the phone gets a
push; the workflow passes github.repository_owner, never stored here).
Master log (#2921, part of #1728): when the server-down alert opens, one
line goes to tools/master-log (part heartbeat, kind heartbeat.missing,
level 2); when it closes, one at level 1. Best effort: a missing or
failing master-log changes nothing (exit code included). Env
MASTER_LOG_CMD replaces the command (tests).
Plan: wiki/plans/heartbeat.md (card #46).
"""
import json, os, re, subprocess, sys, time

GH = os.environ.get("GH", "gh")
REPO = os.environ.get("REPO") or os.environ.get("GITHUB_REPOSITORY", "")
MAX_AGE = int(os.environ.get("MAX_AGE_MIN", "60")) * 60
QUEUE_MAX = int(os.environ.get("QUEUE_MAX_AGE_MIN", "30")) * 60
STUCK_MIN = int(os.environ.get("STUCK_MAX_MIN", "120")) * 60
HEALTH_MAX = int(os.environ.get("HEALTH_MAX_AGE_MIN", "10")) * 60
LOGIN_WARN = int(os.environ.get("LOGIN_WARN_DAYS", "3")) * 86400
NOW = int(os.environ.get("NOW") or time.time())
WHO = os.environ.get("NOTIFY_LOGIN", "").strip()
MANAGER_MARK = "<!-- manager-session-alarm -->"  # check-manager-session.py
TAG = "[L4 heartbeat]"  # #434: own speaker tag (board tag L4 heartbeat)


def master_log(level, mins, msg):
    """#2921: one master-log line, best effort (like check-disk-usage):
    any failure is swallowed."""
    cmd = os.environ.get("MASTER_LOG_CMD") or os.path.join(
        os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(
            os.path.realpath(__file__))))), "tools", "master-log")
    try:
        subprocess.run([cmd, "add", "heartbeat", "heartbeat.missing",
                        str(level), "server", f"{msg} ({mins} min)"],
                       stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, timeout=20)
    except Exception:  # noqa: BLE001 -- logging is best effort
        pass


def api(path, *args):
    out = subprocess.run([GH, "api", path, *args], check=True,
                         capture_output=True, text=True).stdout
    return json.loads(out) if out.strip() else None


def open_issues(label):
    items = api(f"repos/{REPO}/issues?labels={label}&state=open&per_page=10")
    return [i for i in items if "pull_request" not in i]


def alert(label, bad, title, text, mins, lim, unit="min"):
    """Open one issue labelled `label` while bad; close it when good again."""
    open_ = open_issues(label)
    if bad and not open_:
        a = api(f"repos/{REPO}/issues", "-X", "POST", "-f", f"title={title} ({mins} {unit})",
                "-f", "body=" + text.format(m=mins, lim=lim) + (f" cc @{WHO}" if WHO else ""),
                "-f", f"labels[]={label}", *(["-f", f"assignees[]={WHO}"] if WHO else []))
        print(f"{label}: opened alert #{a['number']}")
    elif not bad:
        # The server's own manager-session alarm (#304) shares the
        # claude-stuck label; only check-manager-session may close it.
        for al in [x for x in open_ if MANAGER_MARK not in (x.get("body") or "")]:
            api(f"repos/{REPO}/issues/{al['number']}/comments", "-X", "POST",
                "-f", f"body={TAG} Recovered. Closing." if unit != "min" else f"body={TAG} Recovered ({mins} min old). Closing.")
            api(f"repos/{REPO}/issues/{al['number']}", "-X", "PATCH", "-f", "state=closed")
            print(f"{label}: closed alert #{al['number']}")


def main():
    if "/" not in REPO:
        sys.exit("check-heartbeat: set REPO=OWNER/REPO")
    # Public repo: only the repo OWNER's issue counts (a stranger's fake
    # with a fresh time must not hide a dead server).
    beats = [b for b in open_issues("heartbeat") if b.get("author_association") == "OWNER"]
    if not beats:
        sys.exit("check-heartbeat: no open issue labelled heartbeat (from the repo owner)")
    m = re.search(r"^last-seen-epoch: (\d+)\s*$", beats[0].get("body") or "", re.M)
    if not m:
        sys.exit("check-heartbeat: no last-seen-epoch in the heartbeat issue")
    age = NOW - int(m.group(1))
    q = re.search(r"^queue-last-ok-epoch: (\d+)\s*$", beats[0].get("body") or "", re.M)
    if q and age <= MAX_AGE:
        alert("secretary-down", NOW - int(q.group(1)) > QUEUE_MAX,
              "Secretary stalled", "The server is alive, but the secretary has not "
              "collected from GitHub for {m} minutes (limit {lim}): new issues and "
              "comments are not reaching Claude. Check the secretary clock job and gh login.",
              (NOW - int(q.group(1))) // 60, QUEUE_MAX // 60)
    o = re.search(r"^queue-oldest-min: (\d+)\s*$", beats[0].get("body") or "", re.M)
    if o and age <= MAX_AGE:
        alert("claude-stuck", int(o.group(1)) > STUCK_MIN // 60,
              "Claude not answering", "The server is alive, but your oldest issue or "
              "comment has waited {m} minutes for Claude (limit {lim}). Claude may be "
              "hung or busy for too long: look at the session (`w`) or restart it.",
              int(o.group(1)), STUCK_MIN // 60)
    h = re.search(r"^health-last-run: (\d+)\s*$", beats[0].get("body") or "", re.M)
    if h and age <= MAX_AGE:
        alert("health-down", NOW - int(h.group(1)) > HEALTH_MAX,
              "Health runner stalled", "The server is alive, but the health runner "
              "has not run for {m} minutes (limit {lim}): no health check is "
              "running. Check the run-health-checks clock job (systemctl --user status run-health-checks-run).",
              (NOW - int(h.group(1))) // 60, HEALTH_MAX // 60)
    li = re.search(r"^claude-login: (yes|no)\s*$", beats[0].get("body") or "", re.M)
    le = re.search(r"^claude-login-expires-epoch: (\d+)\s*$", beats[0].get("body") or "", re.M)
    if li and age <= MAX_AGE:
        left = (int(le.group(1)) - NOW) if le else None
        alert("claude-login", li.group(1) == "no" or (left is not None and left < LOGIN_WARN),
              "Claude login expired or expiring", "Claude on the server is logged out, or "
              "its login ends within {lim} days (hours left: {m}). Claude cannot work "
              "without it: attach (`w`) and run `/login`.",
              "?" if left is None else max(left, 0) // 3600, LOGIN_WARN // 86400, "h left")
    alerts = open_issues("server-down")
    mins = age // 60
    if age > MAX_AGE:
        if alerts:
            print(f"stale ({mins} min); alert #{alerts[0]['number']} already open")
            return
        a = api(f"repos/{REPO}/issues", "-X", "POST",
                "-f", f"title=Server down? No heartbeat for {mins} min",
                "-f", "body=The server has not updated the heartbeat issue "
                      f"#{beats[0]['number']} for {mins} minutes "
                      f"(limit {MAX_AGE // 60}). Check that it is running. "
                      "This issue closes itself when the heartbeat returns."
                      + (f" cc @{WHO}" if WHO else ""),
                "-f", "labels[]=server-down",
                *(["-f", f"assignees[]={WHO}"] if WHO else []))
        master_log(2, mins, "no heartbeat")
        print(f"stale ({mins} min): opened alert #{a['number']}")
        return
    for al in alerts:
        api(f"repos/{REPO}/issues/{al['number']}/comments", "-X", "POST",
            "-f", f"body={TAG} Heartbeat is back ({mins} min old). Closing.")
        api(f"repos/{REPO}/issues/{al['number']}", "-X", "PATCH", "-f", "state=closed")
        master_log(1, mins, "heartbeat is back")
        print(f"fresh: closed alert #{al['number']}")
    print(f"ok: heartbeat {mins} min old")


if __name__ == "__main__":
    main()
