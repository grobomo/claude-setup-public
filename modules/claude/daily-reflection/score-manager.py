#!/usr/bin/python3 -I
"""Manager scorecard for the daily reflection (#325).

Usage: score-manager.py OWNER/REPO [--hours N] [--pr-repo R]
Scores the manager on outcomes over the last N hours (24).
Worker PRs live in the public repo: look there for --pr-repo R,
else env PUBLIC_REPO, else OWNER/REPO (#730).
- idle: minutes workers sat idle while worker-ok cards were
  queued (router states "cap" and "start-fails");
- starved: share of worker time in router state "no-cards" (free
  worker, nothing it may take; #916); OVER above SCORE_STARVE_PCT;
- pr: the oldest open worker PR (branch claudeN/...), wait in h;
- item: the longest wait of any secretary item (created or due
  -> closed, or now if still open);
- Time the manager was usage-limited (5h or weekly >= 100 %,
  from usage-limits.csv) is not its fault (#781): it is cut out
  of item waits and alarm streaks, and shown as an "- info:" line.
- watchdog: office watchdog alarms in the window (#477), by check
  (top 3), and the longest alarm streak; OVER at 30+ min.
Prints markdown: one "- ok:", "- OVER:" or "- no data:" line per
score. The post step turns each "- OVER:" line into a card.
Exit 0 (missing data is a "no data" line), 2 usage.

Data (env, tests stub these):
  ROUTER_HISTORY  heartbeat lines the wake script appends
                  (STATE_DIR/router-history.jsonl)
  SCORE_PRS_CMD   prints JSON [{number,createdAt,headRefName}]
                  (default: gh pr list -R PR_REPO --state open)
  SECRETARY_DB    secretary queue (STATE_DIR/secretary.db)
  WATCHDOG_LOG    office watchdog JSON lines
                  (STATE_DIR/watchdog.log)
  L1_LOG          L2 support log, JSON lines (STATE_DIR/l1.log)
  USAGE_CSV       usage-limits.csv: epoch,5h %,weekly %,weekly
                  reset epoch (STATE_DIR/usage-limits.csv)
  SCORE_NOW       epoch seconds (default: now)
Limits (env): SCORE_IDLE_MIN 30, SCORE_STARVE_PCT 20, SCORE_PR_HOURS 4,
  SCORE_ITEM_MIN 60, SCORE_ALARM_MIN 30.
"""
import csv, datetime, json, os, re, shlex, sqlite3, subprocess, sys, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # -I
from router_history import worker_states, empty_queue_idle  # noqa: E402

STATE = os.environ.get("STATE_DIR") or os.path.expanduser(
    "~/.local/state/claude-setup")
IDLE = ("cap", "start-fails")  # free worker, cards it could take
MAX_GAP = 300  # a longer gap between router runs counts 5 min
WORKER_BRANCH = re.compile(r"claude[2-9]/")


def env_int(k, d):
    try:
        return int(os.environ.get(k) or d)
    except ValueError:
        return d


def idle_minutes(lines, since, now):
    """{worker: idle minutes} from heartbeat JSON lines, or None
    when no line falls in [since, now]."""
    beats, empty = {}, {}
    for line in lines:
        try:
            h = json.loads(line)
            t = int(h["time"])
        except (ValueError, KeyError, TypeError):
            continue
        if since <= t <= now and isinstance(h.get("workers"), dict):
            beats[t] = h["workers"]  # same time twice: one beat
            # #1061: "queued_ok" = open worker-ok cards (router). An
            # empty list: nothing to take, so cap is not idle time.
            # No key (old rows): count as before.
            empty[t] = h.get("queued_ok") == []
    if not beats:
        return None
    ts = sorted(beats)
    out = {}
    for i, t in enumerate(ts):
        nxt = ts[i + 1] if i + 1 < len(ts) else now
        gap = min(nxt - t, MAX_GAP)
        for w, v in beats[t].items():
            out.setdefault(w, 0)
            if (isinstance(v, dict) and v.get("state") in IDLE
                    and not empty[t]):
                out[w] += gap
    return {w: s // 60 for w, s in out.items()}


def limit_windows(rows, now):
    """([(start, end, kind)], merged) from usage-limits.csv rows
    (lists of strings). A window starts at the first row with 5h or
    weekly >= 100 and ends at the next row below 100 (a weekly
    window also at its reset epoch, if sooner), else at NOW.
    Rows with an empty or bad field are skipped (#271)."""
    pts = []
    for r in rows:
        try:
            t = int(r[0])
            v = [float(x) if x.strip() else 0.0 for x in r[1:3]]
        except ValueError:
            continue
        if len(v) < 2:
            continue
        # One empty field is a skipped sample (#271), unless the other
        # one shows a limit: the wake check logs "T,100,," while the
        # session is blocked and writes no statusline rows (#795).
        if any(not x.strip() for x in r[1:3]) and max(v) < 100:
            continue
        h5, wk = v
        try:
            rs = int(r[3])
        except (ValueError, IndexError):
            rs = 0
        pts.append((t, h5, wk, rs))
    pts.sort()
    wins, cur = [], None
    for t, h5, wk, rs in pts:
        kind = "weekly" if wk >= 100 else "5h" if h5 >= 100 else None
        if cur and kind is None:
            wins.append((cur[0], t, cur[1], cur[2]))
            cur = None
        elif kind and not cur:
            cur = (t, kind, rs)
        elif kind == "weekly" and cur:
            cur = (cur[0], "weekly", rs or cur[2])
    if cur:
        wins.append((cur[0], now, cur[1], cur[2]))
    out = []
    for a, b, k, rs in wins:
        if k == "weekly" and a < rs < b:
            b = rs
        out.append((a, min(b, now), k))
    merged = []
    for a, b, _ in sorted(out):
        if merged and a <= merged[-1][1]:
            merged[-1][1] = max(merged[-1][1], b)
        else:
            merged.append([a, b])
    return out, merged


def outside(a, b, merged):
    """Seconds of [a, b] not inside any merged limit window."""
    n = max(0, b - a)
    for x, y in merged:
        n -= max(0, min(b, y) - max(a, x))
    return n


def iso(ts):
    """'2026-12-13T05:00:00Z' -> epoch seconds."""
    return int(datetime.datetime.strptime(ts, "%Y-%m-%dT%H:%M:%SZ")
               .replace(tzinfo=datetime.timezone.utc).timestamp())


def oldest_pr(prs, now):
    """(hours, number) of the oldest worker PR, or None. A draft is a
    PR held on purpose (waits for another card): not counted (#2663)."""
    ws = [(now - iso(p["createdAt"]), p["number"]) for p in prs
          if WORKER_BRANCH.match(p.get("headRefName") or "")
          and not p.get("isDraft")]
    if not ws:
        return None
    s, n = max(ws)
    return s / 3600, n


HUB_KINDS = ("comment", "issue")  # same as tools/secretary (#3222)


def hub_owns_items():
    """True when the replies switch is new or retired (#2087): the
    hub, not the manager, handles comment and issue items."""
    try:
        with open(os.path.join(STATE, "cutover", "replies")) as f:
            return f.read().strip() in ("new", "retired")
    except OSError:
        return False


def longest_item(db, since, now, merged=(), hub=False):
    """(minutes, item id, issue) of the longest secretary wait
    that was still running after SINCE, or None. Time inside the
    MERGED limit windows does not count. HUB true: an item of a hub
    kind that is still open is never given to the manager, so its
    wait is not the manager's (#2087); a closed one still counts."""
    c = sqlite3.connect(f"file:{db}?mode=ro", uri=True, timeout=5)
    try:
        rows = c.execute("SELECT id, issue, COALESCE(due, created),"
                         " closed_at, status, %s FROM items"
                         % ("kind" if hub else "NULL")).fetchall()
    finally:
        c.close()
    best = None
    for iid, issue, start, closed, st, kind in rows:
        if hub and kind in HUB_KINDS and st not in ("done", "deferred"):
            continue
        try:
            a = iso(start)
            b = iso(closed) if st in ("done", "deferred") else now
        except (TypeError, ValueError):
            continue
        if b < since or a > now:
            continue
        w = (outside(a, b, merged) // 60, iid, issue)
        best = max(best, w) if best else w
    return best


def check_name(key):
    """Group a watchdog key: 'manager:down' -> itself, worker
    keys (long messages) -> 'worker', 'remote:HOST:down' ->
    'remote:down'."""
    p = str(key).split(":")
    if p[0] == "worker" or len(p) < 2:
        return p[0]
    return p[0] + ":" + p[-1] if p[0] == "remote" else ":".join(p[:2])


def watchdog_alarms(lines, since, now, merged=()):
    """(alarms, {check: n}, longest minutes, bad) from watchdog.log
    lines (events "seen" and "fixed" of check-office.py). An alarm
    is one streak of a key: it starts at its first "seen" in
    [since, now] and ends at "fixed", else at its last "seen".
    SINCE and NOW are inclusive. Time inside the MERGED limit
    windows is cut from the streak length. bad = lines skipped."""
    open_, n, by, longest, bad = {}, 0, {}, 0, 0
    for ln in lines:
        if not ln.strip():
            continue
        try:
            e = json.loads(ln)
            t, ev, k = int(e["time"]), e["event"], e["key"]
            if not isinstance(k, str):
                raise TypeError
        except (ValueError, KeyError, TypeError):
            bad += 1
            continue
        if not since <= t <= now or ev not in ("seen", "fixed"):
            continue
        if ev == "seen":
            if k not in open_ or e.get("streak") == 1:
                if k in open_:
                    longest = max(longest, outside(*open_[k], merged))
                open_[k] = [t, t]
                n += 1
                c = check_name(k)
                by[c] = by.get(c, 0) + 1
            else:
                open_[k][1] = t
        elif k in open_:
            a, _ = open_.pop(k)
            longest = max(longest, outside(a, t, merged))
    for a, b in open_.values():
        longest = max(longest, outside(a, b, merged))
    return n, by, longest // 60, bad


def l2_answers(lines, since, now):
    """(count, bad) of l1.log entries with auto_ask true whose "at"
    ("YYYY-MM-DD HH:MM:SS TZ", local time) is in [since, now]."""
    n = bad = 0
    for ln in lines:
        if not ln.strip():
            continue
        try:
            e = json.loads(ln)
            t = time.mktime(time.strptime(e["at"][:19],
                                          "%Y-%m-%d %H:%M:%S"))
            a = e.get("auto_ask")
        except (ValueError, KeyError, TypeError, AttributeError,
                OverflowError):
            bad += 1
            continue
        if a is True and since <= t <= now:
            n += 1
    return n, bad


def line(over, text):
    return f"- {'OVER' if over else 'ok'}: {text}"


def starved_line(lines, since, now, lim):
    """Score line: % of worker time in "no-cards", or no data."""
    st = worker_states(lines, since, now)
    tot = sum(st.values())
    if not tot:
        return "- no data: starved workers (no router history)"
    pct = 100 * st.get("no-cards", 0) / tot
    return line(pct > lim, f"starved: {pct:.0f} % of worker time "
                f"no-cards; limit {lim} %")


def uncarded_line(now):
    """#4447: user keys older than 1 h (or at the claim limit) with no
    card, from p0_step.py uncarded; target 0."""
    d = os.environ.get("PLANNER_STATE_DIR") or os.path.expanduser(
        "~/.local/state/planner-run")
    feed = os.environ.get("P0_STEP_FEED")
    if not feed:  # #4797: the feed file is named by planner-feed.path
        try:
            with open(os.path.join(d, "planner-feed.path"),
                      encoding="utf-8") as f:
                feed = f.read().strip()
        except OSError:
            feed = ""
    if not feed or not os.path.exists(feed):
        return "- no data: user keys with no card (no feed)"
    env = dict(os.environ)
    env.setdefault("P0_STEP_CLAIMS", os.path.join(d, "p0-step-claims.jsonl"))
    step = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                        "..", "runner", "p0_step.py")
    try:
        r = subprocess.run([sys.executable, "-I", step, "uncarded",
                            "--feed", feed], capture_output=True, text=True,
                           timeout=90, env=env, stdin=subprocess.DEVNULL)
        n = int(r.stdout.strip())
    except (OSError, ValueError, subprocess.SubprocessError):
        return "- no data: user keys with no card"
    return line(n > 0, f"user keys older than 1 h with no card: {n}; "
                "target 0")


def score(repo, hours, now, runner=subprocess.run, pr_repo=None):
    pr_repo = pr_repo or os.environ.get("PUBLIC_REPO") or repo
    since = now - hours * 3600
    out = [f"## Manager scorecard ({hours} h)", ""]
    lim = env_int("SCORE_IDLE_MIN", 30)
    p = os.environ.get("ROUTER_HISTORY") or os.path.join(
        STATE, "router-history.jsonl")
    try:
        with open(p, encoding="utf-8") as f:
            hist = f.readlines()
    except OSError:
        hist = []
    idle = idle_minutes(hist, since, now)
    if idle is None:
        out.append("- no data: idle workers (no router history)")
    else:
        tot = sum(idle.values())
        per = ", ".join(f"{w} {m}" for w, m in sorted(idle.items())
                        if m)
        out.append(line(tot > lim, f"workers idle {tot} min while "
                        f"worker-ok cards were queued"
                        + (f" ({per})" if per else "")
                        + f"; limit {lim}"))
    out.append(starved_line(hist, since, now,
                            env_int("SCORE_STARVE_PCT", 20)))
    if hist:
        eq = empty_queue_idle(hist, since, now)
        per = ", ".join(f"{w} {s // 60}" for w, s in sorted(eq.items())
                        if s >= 60)
        out.append(f"- info: empty-queue idle {sum(eq.values()) // 60} min"
                   + (f" ({per})" if per else "") + "; target 0")
    lim = env_int("SCORE_PR_HOURS", 4)
    cmd = shlex.split(os.environ.get("SCORE_PRS_CMD") or
                      "gh pr list --state open --limit 100 --json "
                      "number,createdAt,headRefName,isDraft -R") + [pr_repo]
    try:
        r = runner(cmd, capture_output=True, text=True, timeout=60,
                   stdin=subprocess.DEVNULL)
        prs = json.loads(r.stdout) if r.returncode == 0 else None
    except (OSError, ValueError, subprocess.SubprocessError):
        prs = None
    if not isinstance(prs, list):
        out.append("- no data: worker PRs (gh failed)")
    else:
        try:
            o = oldest_pr(prs, now)
        except (KeyError, TypeError, ValueError):
            o = "bad"
        if o == "bad":
            out.append("- no data: worker PRs (bad JSON)")
        elif o is None:
            out.append(line(False, "no open worker PR"))
        else:
            out.append(line(o[0] > lim, f"oldest open worker PR "
                            f"#{o[1]} waits {o[0]:.1f} h; limit {lim}"))
    p = os.environ.get("USAGE_CSV") or os.path.join(
        STATE, "usage-limits.csv")
    try:
        with open(p, encoding="utf-8", errors="replace") as f:
            wins, merged = limit_windows(csv.reader(f), now)
    except (OSError, csv.Error):
        wins, merged = None, []
    lim = env_int("SCORE_ITEM_MIN", 60)
    db = os.environ.get("SECRETARY_DB") or os.path.join(
        STATE, "secretary.db")
    try:
        it = longest_item(db, since, now, merged,
                          hub_owns_items()) if os.path.exists(db) \
            else "none"
    except sqlite3.Error:
        it = "none"
    if it == "none":
        out.append("- no data: secretary items (no queue)")
    elif it is None:
        out.append(line(False, "no secretary item"))
    else:
        m, iid, issue = it
        where = f" (#{issue})" if issue else ""
        out.append(line(m > lim, f"longest secretary item wait "
                        f"{m} min, item {iid}{where}; limit {lim}"))
    lim = env_int("SCORE_ALARM_MIN", 30)
    p = os.environ.get("WATCHDOG_LOG") or os.path.join(
        STATE, "watchdog.log")
    try:
        with open(p, encoding="utf-8", errors="replace") as f:
            w = watchdog_alarms(f, since, now, merged)
        empty = w[0] == 0 and w[3] == 0 and not os.path.getsize(p)
    except OSError:  # also if the log vanishes after open
        w = None
        empty = False
    if w is None or empty:
        out.append("- no data: watchdog: no log")
    else:
        n, by, mx, bad = w
        top = sorted(by.items(), key=lambda x: (-x[1], x[0]))[:3]
        txt = f"watchdog: {n} alarms"
        if top:
            txt += " (" + ", ".join(f"{c} {m}" for c, m in top) + ")"
        txt += f", longest {mx} min; limit {lim}"
        if bad:
            txt += f"; {bad} bad lines skipped"
        out.append(line(mx >= lim, txt))
    p = os.environ.get("L1_LOG") or os.path.join(STATE, "l1.log")
    try:
        with open(p, encoding="utf-8", errors="replace") as f:
            n, bad = l2_answers(f, since, now)
    except OSError:
        out.append("- no data: L2 answers: no log")
    else:
        txt = f"L2 answers: {n} in {hours} h"
        if bad:
            txt += f"; {bad} bad lines skipped"
        out.append(line(False, txt))
    out.append(uncarded_line(now))
    if wins is None:
        out.append("- no data: usage limits")
    else:
        for k in ("weekly", "5h"):
            m = sum(max(0, min(b, now) - max(a, since))
                    for a, b, kk in wins
                    if kk == k) // 60
            if m:
                out.append(f"- info: manager usage-limited {m} min "
                           f"({k})")
    return "\n".join(out) + "\n"


def main(argv, runner=subprocess.run):
    args = list(argv)
    hours = 24
    if "--hours" in args:
        i = args.index("--hours")
        v = args[i + 1] if i + 1 < len(args) else ""
        if not v.isdigit() or int(v) < 1:
            args = []
        else:
            hours = int(v)
            del args[i:i + 2]
    pr_repo = None
    if "--pr-repo" in args:
        i = args.index("--pr-repo")
        pr_repo = args[i + 1] if i + 1 < len(args) else ""
        if "/" not in pr_repo:
            args = []
        else:
            del args[i:i + 2]
    if len(args) != 1 or "/" not in args[0]:
        print(next(x for x in __doc__.splitlines()
                   if x.startswith("Usage")), file=sys.stderr)
        return 2
    now = env_int("SCORE_NOW", 0) or int(time.time())
    print(score(args[0], hours, now, runner, pr_repo), end="")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
