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
Digest (#1136, plan wiki/plans/manager-duties.md card F): while the issue
is open, a tick at least DIGEST_MIN (60) after the last one EDITS the
issue body (no new comment, so no new push) with what waits on the
manager, per duty number of that plan: 1 refused PRs, 2 protected PRs,
3 secretary queue (count, oldest), 5 flagged cards, 12 manager-labelled
Queued cards. Read-only sources: the secretary db, the flag log and
`board cards-json` (all already used by other timers). A source that
fails shows "unknown", never stops the alert. When ALERT-claude-work
exists the first line says so; the body never @mentions anyone (#3922).
Env: HEARTBEAT_REPO (OWNER/REPO, from heartbeat.env), GH (gh),
CLAUDE_LOCK, STATE_DIR, DOWN_MAX_MIN, PAUSE_MINS, NOTIFY_LOGIN
(default: the repo owner; @mentioned + assigned for a phone push),
SECRETARY_DB, ROUTE_FLAGS, BOARD (command; default tools/board),
DIGEST_MIN, NOW (tests), BOOT_TIME (tests; default btime from /proc/stat).
"""
import calendar, fcntl, json, os, shlex, sqlite3, subprocess, sys, time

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
DIGEST_AT = os.path.join(STATE, "manager-down-digest")  # epoch of the last body edit
CAP_MENTIONED = os.path.join(STATE, "manager-down-cap-mentioned")
DIGEST_EVERY = int(os.environ.get("DIGEST_MIN", "60")) * 60
HERE = os.path.dirname(os.path.abspath(__file__))


def api(path, *args):
    out = subprocess.run([GH, "api", path, *args], check=True,
                         capture_output=True, text=True).stdout
    return json.loads(out) if out.strip() else None


def live():
    """True while a manager runs: lock held, or a lockless claude of my
    user (same test as the watchdog: manager-running, #3922)."""
    helper = os.path.join(HERE, "..", "..", "claude", "continuous-work", "manager-running")
    env = dict(os.environ, CLAUDE_LOCK=LOCK)
    try:
        out = subprocess.run([helper], env=env, capture_output=True, text=True,
                             timeout=30).stdout.split()
    except (OSError, subprocess.SubprocessError):
        return False
    return bool(out) and out[0] in ("lock", "lockless")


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
    drop(DIGEST_AT)
    drop(CAP_MENTIONED)
    drop(ALERT)  # only after the close worked: a gh error retries next tick
    drop(SINCE)


# ---- #1136: what waits on the manager (read-only) ----

def epoch(iso):
    try:
        return calendar.timegm(time.strptime(iso, "%Y-%m-%dT%H:%M:%SZ"))
    except (TypeError, ValueError):
        return None


def secretary_items():
    """[(title, created_epoch)] of ready waiting secretary items."""
    p = os.environ.get("SECRETARY_DB") or f"{STATE}/secretary.db"
    c = sqlite3.connect(f"file:{p}?mode=ro", uri=True, timeout=2)
    try:
        rows = c.execute(
            "SELECT title, created FROM items WHERE status='waiting' AND "
            "(due IS NULL OR due <= strftime('%Y-%m-%dT%H:%M:%SZ','now'))"
        ).fetchall()
    finally:
        c.close()
    return [(t or "", epoch(cr)) for t, cr in rows]


def board_cards():
    cmd = shlex.split(os.environ.get("BOARD")
                      or os.path.join(HERE, "..", "..", "..", "tools", "board"))
    r = subprocess.run(cmd + ["cards-json"], capture_output=True, text=True,
                       timeout=120, check=True)
    return json.loads(r.stdout)


def newest_flags():
    """{card: row}: newest flag-log row per card."""
    p = os.environ.get("ROUTE_FLAGS") or f"{STATE}/worker-flags.jsonl"
    out = {}
    try:
        for ln in open(p):
            try:
                r = json.loads(ln)
                n = int(r["card"])
            except (ValueError, KeyError, TypeError):
                continue
            if n not in out or r.get("t", 0) >= out[n].get("t", 0):
                out[n] = r
    except FileNotFoundError:
        pass
    return out


# #3886: row kinds that are not an open flag (retested = handled by
# tools/retest-refused-done)
NOT_FLAGS = ("done", "retested", "rechecked", "recheck-back")  # #4685
REFUSED = ("auto-review refused", "OK is a comment")  # route-merge-green-prs alerts
PROTECTED = "approved but protected"


def oldest(times):
    ts = [t for t in times if t]
    return min(ts) if ts else None


def counts(items, cards, flags):
    """Pure rules. items: [(title, created_epoch)] or None (unreadable);
    cards: cards-json list or None; flags: {card: row}. Returns
    {duty: (n, oldest_epoch) or None (unknown)}. No thing counts twice:
    a secretary item is in exactly one of duties 1, 2, 3; a flagged card
    is not also a Queued card."""
    out = {1: None, 2: None, 3: None, 5: None, 12: None}
    if items is not None:
        for k, f in ((1, lambda t: any(m in t for m in REFUSED)),
                     (2, lambda t: PROTECTED in t)):
            v = [c for t, c in items if f(t)]
            out[k] = (len(v), oldest(v))
        v = [c for t, c in items
             if not any(m in t for m in REFUSED) and PROTECTED not in t]
        out[3] = (len(v), oldest(v))
    if cards is not None:
        open_ = {c["number"]: c for c in cards if c.get("state") == "OPEN"}
        mgr = {n for n, c in open_.items() if "manager" in (c.get("labels") or [])}
        fl = [n for n, r in flags.items()
              if n in mgr and r.get("kind") not in NOT_FLAGS]
        out[5] = (len(fl), oldest(flags[n].get("t") for n in fl))
        q = [n for n in mgr if n not in fl and open_[n].get("status") == "Queued"]
        out[12] = (len(q), oldest(epoch(open_[n].get("updated")) for n in q))
    return out


NAMES = {1: "PRs the gates refused (approve-pr or send back)",
         2: "protected-path PRs (hand-merge-pr)",
         3: "secretary queue (user comments, alerts)",
         5: "flagged cards",
         12: "manager-labelled Queued cards"}


def age(then, now):
    if then is None:
        return ""
    m = max(0, int(now - then)) // 60
    return f", oldest {m // 60} h {m % 60} min" if m >= 60 else f", oldest {m} min"


def digest(cnt, now):
    lines = ["Waiting on the manager (plan manager-duties.md; duty numbers from its list):"]
    for k in sorted(cnt):
        v = cnt[k]
        lines.append(f"- {k}. {NAMES[k]}: " + ("unknown (source unreadable)" if v is None
                     else f"{v[0]}" + (age(v[1], now) if v[0] else "")))
    return "\n".join(lines)


def gather(now):
    def safe(f):
        try:
            return f()
        except Exception:  # a broken source must not stop the alert
            return None
    flags = safe(newest_flags)
    return digest(counts(safe(secretary_items), safe(board_cards),
                         flags if flags is not None else {}), now)


def alert_body(mins, backoff, mention, now):
    first = ("The watchdog stopped restarting the manager session (3 starts in an hour: "
             "ALERT-claude-work). " if backoff else "")
    return (f"{MARKER}\n{first}The server is up, but the manager Claude session has "
            f"not been running for {mins} minutes (limit {DOWN_MAX // 60}). "
            "Look at the session (`w`) and the watchdog log "
            "(claude-work.log). This issue closes itself when the session "
            "is back. (Sent by check-manager-session on the server.)"
            + "\n\n" + gather(now) + "\n\nThe server edits this text hourly.")


def refresh_digest(n, mins):
    """Hourly: edit the open alert body. Never comments."""
    last = read(DIGEST_AT)
    if last is not None and NOW - last < DIGEST_EVERY:
        return
    backoff = os.path.exists(os.path.join(STATE, "ALERT-claude-work"))
    mention = backoff and not os.path.exists(CAP_MENTIONED)
    api(f"repos/{REPO}/issues/{n}", "-X", "PATCH",
        "-f", f"body={alert_body(mins, backoff, mention, NOW)}")
    write(DIGEST_AT, NOW)
    if mention:
        write(CAP_MENTIONED, NOW)
    print(f"down {mins} min: digest edited on alert #{n}")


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
        try:
            refresh_digest(read(ALERT), mins)
        except Exception as e:  # gh trouble: retry next tick
            print(f"digest not edited: {e}")
        return
    backoff = os.path.exists(os.path.join(STATE, "ALERT-claude-work"))
    body = alert_body(mins, backoff, True, NOW)
    a = api(f"repos/{REPO}/issues", "-X", "POST",
            "-f", f"title=Manager Claude down ({mins} min)",
            "-f", f"body={body}", "-f", "labels[]=claude-stuck",
            *(["-f", f"assignees[]={WHO}"] if WHO else []))
    write(ALERT, a["number"])
    write(DIGEST_AT, NOW)
    if backoff:
        write(CAP_MENTIONED, NOW)
    print(f"down {mins} min: opened alert #{a['number']}")


if __name__ == "__main__":
    main()
