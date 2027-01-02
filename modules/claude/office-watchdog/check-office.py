#!/usr/bin/env python3
"""check-office: watch every Claude, log what is wrong (#332).

Plan: wiki/plans/office-watchdog.md (steps 1 and 4). It CHECKS
and LOGS; escalation (below) sends only with WATCHDOG_ESCALATE=1.
It never types into tmux or starts anything. Run it from its own
timer.

Checks (key -> message):
  manager:abandoned    ALERT-claude-work exists (restarts given up)
  manager:down         manager lock is free (no Claude running)
  manager:noresponse   last 2 wake lines got no status step in 5 min
  manager:restart      a start got no transcript write in 5 min
  watchdog:alarm       tools/worker-alarm failed to run
  worker:...           one per line of `worker-alarm show`
  relay:failing        a reply failed to post for RELAY_BLOCK_MIN (10)
                       min: the secretary's own "failing yes" rule
  relay:unsent         an outbox row unsent for RELAY_UNSENT_MIN (15)
                       min (also when the relay never tried)
  watchdog:relay       secretary db exists but could not be read
M4 (#474) opens SECRETARY_DB (default STATE_DIR/secretary.db)
read-only (sqlite mode=ro); a missing db = no secretary = silent.
It never runs `secretary` (its db() writes) and sends nothing.

While STOP-ALL is set (the stop is on purpose) only one check runs:
  stopall:unfinished   stop-all.status says "stopped" but an
                       "as-worker ... route-N" leader is still
                       running or the manager lock is still held
  watchdog:stopall     tools/stop-all-claude could not be loaded
Leaders come from stop-all-claude's own leaders() (env PROC).

  rule:...             #4321 rule gate (decision 0296): read-only,
                       kept out of the problems above; see rule_gate()
  deploy:MSG           a line of STATE_DIR/deploy-alarm.txt (written
                       by tools/deploy-main) from the last 24 h,
                       without its time (#1178, read only)

Each key has a streak (consecutive runs seen); level 1 = first
sighting, 2 = second in a row, 3 = third or more. A key that
clears logs "fixed" only (no message).

Escalation (#478, plan Design 6), OFF unless WATCHDOG_ESCALATE=1;
off = one "would_escalate" log line per action, nothing sent:
  level 1             log only
  level 2             "item": secretary add-local alert (to the
                      manager); skipped while the manager is down
                      (manager:down/abandoned/noresponse), which
                      goes straight to "comment"
  level 3, manager down, or a relay:* key
                      "comment": secretary say on the worker's
                      card (#N in the key), else #262
  relay down (any relay:* key): "alert" instead of "comment":
                      STATE_DIR/ALERT-watchdog (session facts)
Urgent tier (#1178): a key at streak WATCHDOG_URGENT_RUNS (48,
4 h at the 5 min timer) or more sends one more "item": add-local
alert "watchdog urgent: KEY", once per key per local day (it
counts in tools/secretary urgent()). Close it with secretary done.
Alarm agent inbox (#1179, plan alarm-agent Design 1-3, 9): an
allowlisted key (AGENT_KINDS: STUCK PR, CRASHED, HUNG, LONG,
START FAILS) at streak WATCHDOG_AGENT_RUNS (6) appends one line
{key, first, msg} to STATE_DIR/alarm-inbox.jsonl. Keys drop
"for N min", "running N min", "after N fix runs" (the message
keeps them). A key in STATE_DIR/alarm-handoffs.json ({key: card},
the agent's open handoffs) gets no item or comment ("held" event);
the urgent tier still fires.
Caps (watchdog-state.json): comment/alert once per key per 6 h;
3 comments per day (local date) overall. A failed send is logged
"escalate_failed" and not counted. SECRETARY_CMD (default
tools/secretary) is the only way out; never raw gh.

Files (STATE_DIR, default ~/.local/state/claude-setup):
  watchdog.log         JSON lines: seen / fixed events
  watchdog.json        latest run: {"time", "problems": {...}}
  watchdog-state.json  streaks
  watchdog.lock        flock: overlapping runs exit 0 at once
Env (tests): STATE_DIR, WATCHDOG_NOW (epoch), CLAUDE_LOCK,
  WORKER_ALARM_CMD (default tools/worker-alarm show),
  TRANSCRIPT_DIR (the manager's project dir under ~/.claude),
  WATCHDOG_STATUS (default STATE_DIR/status/NAME.json),
  CLAUDE_STATUS_NAME (default claude), WAKE_GRACE_MIN (5).
Remote workers (#471, only when ROUTE_REMOTE=1): the roster comes
from tools/route-cards-to-workers (roster(), not copied); each
host is asked once per run for worker-ctl's "status" verb through
the router's ssh() (ROUTE_SSH / ROUTE_CTL_USER, BatchMode;
HostDown = down, #1116). A running route row whose remote status
is not the same running pid gives the local CRASHED line; a live
one gets HUNG (no step for ALARM_HUNG_MIN, 15) and LONG (over
ALARM_LONG_MIN, 70), the worker-alarm thresholds, from the
status file's "time" and the route's start (keys without minutes). A host that does not answer
gives remote:HOST:down, and one "alarm" event per host per hour.
Never a start, stop or wake. Env: ROUTE_DB (default
STATE_DIR/routes.db), ROUTE_ROSTER, ROUTE_SSH, ROUTE_CTL_USER,
ROUTE_SSH_TIMEOUT (30), REMOTE_ALARM_GAP (3600 s).
"""
import calendar
import fcntl
import importlib.machinery
import importlib.util
import json
import os
import re
import shlex
import sqlite3
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "..", "tools"))
from board_repo import board_repo, full_ref  # noqa: E402  (#768)
GRACE_DEFAULT = 5
WINDOW = 3600  # only look at wakes and starts this recent


def builds_new():
    """#1957: builds is cut over: the router files are stale, skip them."""
    sys.path.insert(0, os.path.join(HERE, "..", "..", "cutover"))
    try:
        import cutover
        return cutover.is_new("builds")
    except Exception:
        return False
    finally:
        sys.path.pop(0)


def env(k, d):
    return os.environ.get(k) or d


def state_dir():
    return env("STATE_DIR", os.path.expanduser("~/.local/state/claude-setup"))


def load(p):
    try:
        with open(p, encoding="utf-8") as f:
            d = json.load(f)
        return d if isinstance(d, dict) else {}
    except (OSError, ValueError):
        return {}


def save(p, obj):
    with open(p + ".tmp", "w") as f:
        json.dump(obj, f)
    os.replace(p + ".tmp", p)


def grace():
    try:
        return int(env("WAKE_GRACE_MIN", str(GRACE_DEFAULT))) * 60
    except ValueError:
        return GRACE_DEFAULT * 60


def lock_free(path):
    """True when nobody holds the manager lock (flock -n, see flock(2))."""
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        fd = os.open(path, os.O_RDWR | os.O_CREAT, 0o600)
    except OSError:
        return None  # cannot tell: no verdict
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return True
    except OSError:
        return False
    finally:
        os.close(fd)  # closing also drops our lock


def status_time():
    name = env("CLAUDE_STATUS_NAME", "claude")
    p = env("WATCHDOG_STATUS", os.path.join(state_dir(), "status", name + ".json"))
    try:
        return int(load(p).get("time", 0))
    except (TypeError, ValueError):
        return 0


WAKE_RE = re.compile(r"^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d) wake: woke Claude")


def wake_times(now):
    """Epochs of recent 'woke Claude' lines, oldest first (local time)."""
    out = []
    try:
        with open(os.path.join(state_dir(), "claude-work.log"), errors="replace") as f:
            lines = f.readlines()[-2000:]
    except OSError:
        return out
    for ln in lines:
        m = WAKE_RE.match(ln)
        if not m:
            continue
        try:
            t = int(time.mktime(time.strptime(m.group(1), "%Y-%m-%d %H:%M:%S")))
        except (ValueError, OverflowError):
            continue
        if 0 <= now - t <= WINDOW:  # a time in the future = clock jump: ignore
            out.append(t)
    return sorted(out)


def start_times(now):
    """Epochs of recent real starts (not boot/resume) in claude-work.starts."""
    out = []
    try:
        with open(os.path.join(state_dir(), "claude-work.starts"), errors="replace") as f:
            lines = f.readlines()[-200:]
    except OSError:
        return out
    for ln in lines:
        w = ln.split()
        if not w or not w[0].isdigit():
            continue
        t = int(w[0])
        if 0 <= now - t <= WINDOW and not (len(w) > 1 and w[1] in ("boot", "resume")):
            out.append(t)
    return sorted(out)


def newest_write(d):
    best = 0
    try:
        for n in os.listdir(d):
            if n.endswith(".jsonl"):
                best = max(best, int(os.path.getmtime(os.path.join(d, n))))
    except OSError:
        pass
    return best


def manager_checks(now):
    p = {}
    sd = state_dir()
    if os.path.exists(os.path.join(sd, "ALERT-claude-work")):
        p["manager:abandoned"] = "restarts were given up (ALERT-claude-work)"
    free = lock_free(env("CLAUDE_LOCK", os.path.expanduser("~/.cache/claude/claude.lock")))
    if free:
        p["manager:down"] = "no Claude holds the manager lock"
    g = grace()
    st = status_time()
    # M2: the two newest wakes that are old enough to judge both failed
    judged = [t for t in wake_times(now) if now - t >= g]
    if len(judged) >= 2 and all(st < t for t in judged[-2:]):
        p["manager:noresponse"] = "last 2 wakes got no status step"
    # M3: the newest start that is old enough must show a transcript write
    starts = [t for t in start_times(now) if now - t >= g]
    td = env("TRANSCRIPT_DIR", "")
    if starts and td and newest_write(td) < starts[-1]:
        p["manager:restart"] = "a restart wrote no transcript"
    return p


# #1179 (alarm-agent plan Design 3): counts that change while an alarm
# lasts; stripped from the key (the message keeps them) so one key
COUNTS = re.compile(r"\s*\b(?:for \d+ min|running \d+ min|after \d+ fix runs)\b")
# Design 2: keys the alarm agent may take; the rest stays with L4.
# Source of truth; wiki/howto/alarm-runbook.md mirrors it.
AGENT_KINDS = ("STUCK PR", "CRASHED", "HUNG", "LONG", "START FAILS")
AGENT_RE = re.compile(r"^worker:\S+ (?:" + "|".join(AGENT_KINDS) + r"):")


# #1368: nor the card list of "START FAILS: #1 #2 did not start" or the
# count of "ALL IDLE: 7 worker-ok cards": a new key is a new alarm.
LISTS = ((re.compile(r"(START FAILS:)(?: #\d+)+"), r"\1"),
         # #2975: the text joined to ALL IDLE (LOW-BUSY, HOST-BUSY) moves
         (re.compile(r"(ALL IDLE:).*"), r"\1"),
         # #2975: minutes since the last run, and the failing step names
         (re.compile(r"(ROUTER DEAD:).*"), r"\1"),
         (re.compile(r"(ROUTER ERRORS:).*"), r"\1"),
         (re.compile(r"(MERGE BACKLOG:).*"), r"\1"),  # #1396
         # #1537: lines whose numbers move while the alarm lasts (587 alarms
         # a day from a few long ones): keep the kind and the worker only
         (re.compile(r"(LOW-BUSY \S+) \d+%.*"), r"\1"),
         # #2975: the worker names in a fleet line come and go
         (re.compile(r"(LOW-BUSY fleet:) \S+ (\S+) \d+m"), r"\1 \2"),
         (re.compile(r"(LOW-SUPPLY:).*"), r"\1"),
         (re.compile(r"(SLOW-DISPATCH:).*"), r"\1"),
         (re.compile(r"(HOST-BUSY \S+) \d+m.*"), r"\1"),
         (re.compile(r"(NO CARDS:) \d+ startable.*"), r"\1"),
         (re.compile(r"(MERGE STALLED: PR \d+) .*"), r"\1"),
         # #2665: 44 "worker" alarms in a day, 320 min longest: these lines
         # change text while the fault lasts (cause moves, ESCALATE joins,
         # % grows, retired-key list shifts); each change was a new alarm
         (re.compile(r"(OLD PR: .*?\(limit \d+\)) reason .*"), r"\1"),
         (re.compile(r"(DISK:) root disk \d+%.*"), r"\1"),
         (re.compile(r"(RETIRED-KEY:).*"), r"\1"))


def norm(key):
    key = COUNTS.sub("", key)
    for rx, sub in LISTS:
        key = rx.sub(sub, key)
    return key.strip()


def agent_key(k):
    return bool(AGENT_RE.match(k))


def worker_checks():
    cmd = env("WORKER_ALARM_CMD", "")
    argv = cmd.split() if cmd else [os.path.join(HERE, "..", "..", "..", "tools", "worker-alarm"), "show"]
    try:
        r = subprocess.run(argv, capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired) as e:
        return {"watchdog:alarm": f"worker-alarm did not run ({type(e).__name__})"}
    if r.returncode != 0:
        return {"watchdog:alarm": f"worker-alarm exit {r.returncode}"}
    p = {}
    for ln in r.stdout.splitlines():
        ln = ln.strip()
        if ln:
            # drop the "(N min)" age so the key stays the same while it lasts
            # #1064: nor the "; free: claude3, claude4" list of NO CARDS
            # #1067: nor the hours of "OLD PR: #N PR M open 5 h (limit 4)"
            key = re.sub(r" (open|for) \d+ h \(", r" \1 (", ln)  # #1358: also "approved but not merged for N h"
            key = re.sub(r" \(cache \d+ min old\)", "", key)  # #1283
            key = "worker:" + norm(re.sub(r"(; free: .*?)?\s*\(\d+ min\)$", "", key))[:120]
            p[key] = ln
    return p


DEPLOY_RE = re.compile(r"^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d) (.*\S)\s*$")


def deploy_checks(now):
    """#1178: deploy-main alarm lines of the last 24 h (local time) as
    deploy:MESSAGE. Read only: deploy-main appends from its own process.
    #1472: lines at or before the last clean deploy-main run
    (deploy-ok-stamp epoch; else the mtime of deploy-last-commit.txt)
    are dropped, so a later good run clears the alarm."""
    out = {}
    ok = 0
    for name, conv in (("deploy-ok-stamp", lambda p: int(open(p).read().strip())),
                       ("deploy-last-commit.txt", lambda p: int(os.path.getmtime(p)))):
        try:
            ok = conv(os.path.join(state_dir(), name))
            break
        except (OSError, ValueError):
            continue
    try:
        with open(os.path.join(state_dir(), "deploy-alarm.txt"), errors="replace") as f:
            lines = f.readlines()[-500:]
    except OSError:
        return out
    for ln in lines:
        m = DEPLOY_RE.match(ln)
        if not m:
            continue
        try:
            t = int(time.mktime(time.strptime(m.group(1), "%Y-%m-%d %H:%M:%S")))
        except (ValueError, OverflowError):
            continue
        if 0 <= now - t < 86400 and t > ok:
            msg = re.sub(r"^deploy-main:\s*", "", m.group(2))
            out["deploy:" + msg[:120]] = "deploy alarm: " + msg
    return out


def tool_module(name):
    """tools/NAME as a module (it has no .py name)."""
    p = os.path.join(HERE, "..", "..", "..", "tools", name)
    ld = importlib.machinery.SourceFileLoader(name.replace("-", "_"), p)
    spec = importlib.util.spec_from_loader(ld.name, ld)
    m = importlib.util.module_from_spec(spec)
    ld.exec_module(m)
    return m


def host_status(rt, host):
    """{worker: {"routes": {card: row}, "step": epoch}} from worker-ctl
    status on host, or None when the host did not answer well (ssh
    failed, timed out, bad JSON). Asked through the router's ssh()
    (#470, #1116), so the ssh options and HostDown are the router's.
    step = the time in the worker's last status file (0 if none)."""
    try:
        r = rt.ssh(host, "status", tmo=int(env("ROUTE_SSH_TIMEOUT", "30")))
        if r.returncode != 0:
            return None
        out = {}
        for ln in r.stdout.splitlines():
            j = json.loads(ln)
            step = 0
            try:
                step = int(json.loads(j.get("status") or "{}").get("time", 0))
            except (ValueError, TypeError, AttributeError):
                pass
            out[j["user"]] = {"routes": {x["card"]: x for x in j["routes"]},
                              "step": step}
        return out
    except (rt.HostDown, OSError, ValueError, KeyError, TypeError):
        return None


def running_rows():
    """(card, worker, pid, st, started) of every running route row.
    #1957: none once builds is cut over (routes.db is stale)."""
    if builds_new():
        return []
    p = env("ROUTE_DB", os.path.join(state_dir(), "routes.db"))
    if not os.path.exists(p):
        return []
    try:
        c = sqlite3.connect(f"file:{p}?mode=ro", uri=True)
        return c.execute("SELECT card, worker, pid, st, started FROM routes"
                         " WHERE state='running'").fetchall()
    except sqlite3.Error:
        return []


def remote_checks(now):
    """(problems, down hosts). Nothing unless ROUTE_REMOTE=1 and a roster."""
    if env("ROUTE_REMOTE", "") != "1":
        return {}, []
    try:
        rt = tool_module("route-cards-to-workers")
        ro = rt.roster()
    except Exception as e:  # a broken router file must not stop the watchdog
        return {"watchdog:remote": f"roster not read ({type(e).__name__})"}, []
    if not ro:
        return {}, []
    workers, host, _ = ro
    rows = running_rows()
    p, down = {}, []
    for h in sorted(set(host.values())):
        st = host_status(rt, h)
        if st is None:
            down.append(h)
            p[f"remote:{h}:down"] = f"host {h} did not answer worker-ctl status"
            continue
        for card, w, pid, stt, started in rows:
            if host.get(w) != h:
                continue
            ws = st.get(w) or {}
            r = (ws.get("routes") or {}).get(card) or {}
            if not (pid and r.get("state") == "running"
                    and r.get("pid") == pid and r.get("start") == stt):
                # same line (and so same key) as a local worker-alarm CRASHED
                p[f"worker:{w} CRASHED: #{card} process gone, router did not clean up"] = (
                    f"{w} CRASHED: #{card} process gone, router did not clean up")
                continue
            # same thresholds as worker-alarm (ALARM_LONG_MIN, ALARM_HUNG_MIN);
            # the key has no minutes, so the streak survives
            started = int(started or now)
            run_s = now - started
            if run_s > mins_env("ALARM_LONG_MIN", 70):
                p[f"worker:{w} LONG: #{card}"] = f"{w} LONG: #{card} running {run_s // 60} min"
            quiet = now - max(int(ws.get("step") or 0), started)
            if quiet >= mins_env("ALARM_HUNG_MIN", 15):
                p[f"worker:{w} HUNG: #{card}"] = (
                    f"{w} HUNG: #{card} no new step for {quiet // 60} min")
    return p, down


def iso(t):
    """epoch -> the secretary's UTC time text (sorts like the time)."""
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(t))


def mins_env(k, d):
    try:
        return int(env(k, str(d))) * 60
    except ValueError:
        return d * 60


def relay_checks(now):
    """M4: the GitHub relay (secretary outbox), read-only."""
    p = env("SECRETARY_DB", os.path.join(state_dir(), "secretary.db"))
    if not os.path.exists(p):
        return {}
    try:
        c = sqlite3.connect(f"file:{p}?mode=ro", uri=True)
        try:
            # same rule as tools/secretary blocked() -> "failing yes";
            # a dead row (404 three times, #910) is skipped there too
            live = "sent_at IS NULL AND COALESCE(last_error, '') NOT LIKE 'dead: %'"
            fail = c.execute("SELECT count(*) FROM outbox WHERE " + live + " AND tries > 0"
                             " AND created < ?", (iso(now - mins_env("RELAY_BLOCK_MIN", 10)),)).fetchone()[0]
            old = c.execute("SELECT count(*) FROM outbox WHERE " + live +
                            " AND created <= ?", (iso(now - mins_env("RELAY_UNSENT_MIN", 15)),)).fetchone()[0]
        finally:
            c.close()
    except sqlite3.Error as e:
        return {"watchdog:relay": f"secretary db not read ({type(e).__name__})"}
    out = {}
    if fail:
        out["relay:failing"] = f"relay failing: {fail} reply(s) fail to post"
    if old:
        out["relay:unsent"] = (f"{old} outbox reply(s) unsent for "
                               f"{mins_env('RELAY_UNSENT_MIN', 15) // 60}+ min")
    return out


def stop_checks():
    """While STOP-ALL is set: did a finished stop really stop?"""
    st = load(os.path.join(state_dir(), "stop-all.status"))
    if st.get("state") != "stopped":
        return {}  # still stopping, failed (it said so), or unreadable
    try:
        left = tool_module("stop-all-claude").leaders()
    except Exception as e:  # a broken tool file must not stop the watchdog
        return {"watchdog:stopall": f"stop-all-claude not loaded ({type(e).__name__})"}
    why = []
    if left:
        why.append(f"{len(left)} worker leader(s) still running")
    if lock_free(env("CLAUDE_LOCK", os.path.expanduser("~/.cache/claude/claude.lock"))) is False:
        why.append("manager lock still held")
    return {"stopall:unfinished": "stop did not finish: " + ", ".join(why)} if why else {}


# ---- #4321: rule gate (decision 0296). Read only, outside the manager.
RULE_GAP = KEY_GAP_RULE = 6 * 3600
# command position only: line start or after ; & | ( ` $( (decision 0296)
ROOT_RE = re.compile(r"(?:^|[;&|(`])\s*(?:sudo|su|pkexec|run0)(?:\s|$)"
                     r"|(?:>>?|\btee(?:\s+-a)?)\s*/(?:etc|usr|root)/", re.M)
HEREDOC_RE = re.compile(r"<<-?\s*(['\"]?)(\w+)\1[^\n]*\n.*?^\s*\2\s*$", re.S | re.M)
QUOTED_RE = re.compile(r"'[^']*'|\"(?:\\.|[^\"\\])*\"", re.S)


def code_only(cmd):
    """cmd without heredoc bodies and quoted text, so a word in an
    echo, grep or heredoc is not read as a command."""
    return QUOTED_RE.sub("''", HEREDOC_RE.sub("", cmd))
MANAGES_RE = re.compile(r"(?:^|/)(?:tools|modules|tests|\.github)/")
WORDS = {  # the user's words, shown in the desk item
    "rule:worker-card": "the manager never takes a worker's card",
    "rule:assigned-work": "an assigned card is that worker's alone",
    "rule:root": "no sudo or root writes without the user's approval",
    "rule:manager-manages": "the manager manages, workers build",
}
DO = {
    "rule:worker-card": "tools/doing '' and pick a manager card",
    "rule:assigned-work": "drop the task line; ask the worker",
    "rule:root": "stop; use a gsu plan and Pending approval",
    "rule:manager-manages": "file a worker card for this change",
}


def rule_labels(n):
    """(labels, None) for card n, cached 10 min in rule-labels.json;
    (None, why) when gh is down. RULE_LABELS_CMD (tests) prints one
    label per line for the card number given as its last argument."""
    cp = os.path.join(state_dir(), "rule-labels.json")
    cache = load(cp)
    now = int(env("WATCHDOG_NOW", "0")) or int(time.time())
    c = cache.get(str(n))
    if isinstance(c, dict) and 0 <= now - int(c.get("t", 0)) < 600:
        return c.get("labels", []), None
    repo = board_repo()
    cmd = env("RULE_LABELS_CMD", "")
    argv = shlex.split(cmd) if cmd else ["gh", "issue", "view"]
    argv = argv + [str(n)] if cmd else argv + [str(n)] + (["-R", repo] if repo else []) + [
        "--json", "labels", "-q", ".labels[].name"]
    try:
        r = subprocess.run(argv, capture_output=True, text=True, timeout=20)
    except (OSError, subprocess.SubprocessError) as e:
        return None, type(e).__name__
    if r.returncode != 0:
        return None, f"rc {r.returncode}"
    labels = [x.strip() for x in r.stdout.splitlines() if x.strip()]
    cache[str(n)] = {"t": now, "labels": labels}
    try:
        save(cp, cache)
    except OSError:
        pass
    return labels, None


def assigned_to_other(n):
    """The dl-df866cce matcher: record-claude-status.assigned_holder
    (imported, not copied), with me = the manager's status name."""
    old = os.environ.get("CLAUDE_STATUS_NAME")
    os.environ["CLAUDE_STATUS_NAME"] = env("CLAUDE_STATUS_NAME", "claude")
    try:
        m = importlib.machinery.SourceFileLoader(
            "rcs", os.path.join(HERE, "..", "continuous-work", "record-claude-status.py"))
        spec = importlib.util.spec_from_loader(m.name, m)
        mod = importlib.util.module_from_spec(spec)
        m.exec_module(mod)
        return mod.assigned_holder(n)
    except Exception:
        return None
    finally:
        if old is None:
            os.environ.pop("CLAUDE_STATUS_NAME", None)
        else:
            os.environ["CLAUDE_STATUS_NAME"] = old


def transcript_dir():
    """TRANSCRIPT_DIR, else the manager's project dir under
    ~/.claude/projects: the repo path with every non-alphanumeric
    character turned into '-' (how Claude Code names it)."""
    td = env("TRANSCRIPT_DIR", "")
    if td:
        return td
    repo = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../.."))
    return os.path.join(os.path.expanduser("~/.claude/projects"), re.sub(r"[^A-Za-z0-9]", "-", repo))


def tail_lines(path, nbytes=4_000_000):
    """The last lines of a big file, reading only the last nbytes."""
    with open(path, "rb") as f:
        f.seek(0, os.SEEK_END)
        size = f.tell()
        f.seek(max(0, size - nbytes))
        data = f.read()
    lines = data.decode("utf-8", "replace").splitlines()
    return lines[1:] if size > nbytes else lines  # first may be cut


def denied_by_hook(block):
    """True when a tool_result says a PreToolUse hook refused the call
    (text starts 'PreToolUse:Tool hook error'): the call never ran."""
    c = block.get("content")
    if isinstance(c, list):
        c = " ".join(str(x.get("text", "")) for x in c if isinstance(x, dict))
    return bool(re.match(r"\s*PreToolUse:\S+ hook error", str(c or "")))


def tool_calls(since, until=None):
    """[(name, input)] of the manager's tool calls with since < ts <=
    until (default: no upper bound), from the newest transcript in
    TRANSCRIPT_DIR. Calls a PreToolUse hook denied are left out (#4952:
    they never ran); a call stamped after until waits for the next pass
    (its since), so no call is counted twice."""
    td = transcript_dir()
    try:
        fs = sorted((os.path.getmtime(os.path.join(td, n)), os.path.join(td, n))
                    for n in os.listdir(td) if n.endswith(".jsonl"))
    except OSError:
        return []
    if not fs:
        return []
    out = []
    denied = set()
    try:
        lines = tail_lines(fs[-1][1])
    except OSError:
        return []
    for ln in lines:
        try:
            j = json.loads(ln)
            ts = calendar.timegm(time.strptime(j["timestamp"][:19], "%Y-%m-%dT%H:%M:%S"))
            if ts <= since or (until is not None and ts > until):
                continue
            for b in j["message"]["content"]:
                if b.get("type") == "tool_use":
                    out.append((b.get("id"), b.get("name", ""), b.get("input") or {}))
                elif b.get("type") == "tool_result" and denied_by_hook(b):
                    denied.add(b.get("tool_use_id"))
        except (ValueError, KeyError, TypeError, AttributeError):
            continue
    return [(n, i) for tid, n, i in out if tid is None or tid not in denied]


def rule_breaks(now, since):
    """{key: evidence} of rule breaks seen this pass (read only)."""
    out = {}
    sd = state_dir()
    task = str(load(os.path.join(sd, "status", env("CLAUDE_STATUS_NAME", "claude") + ".json")).get("task")
               or load(os.path.join(sd, "status", env("CLAUDE_STATUS_NAME", "claude") + ".task")).get("task") or "")
    m = re.match(r"#(\d+)", task)
    card = int(m.group(1)) if m else 0
    mgr_card = None  # None = unknown
    if card:
        labs, why = rule_labels(card)
        if labs is None:
            event(now, event="rule_skip", why="labels not read: " + str(why))
        else:
            mgr_card = "manager" in labs and "worker-ok" not in labs
            if not mgr_card:
                out["rule:worker-card"] = f"task '{task[:60]}': #{card} is not a manager card"
            ns = {int(x) for x in re.findall(r"\(part of #(\d+)\)", task)}
            ns |= {int(x) for lb in labs for x in re.findall(r"^assign-of-(\d+)$", lb)}
            ns.add(card)
            for n in sorted(ns):
                w = assigned_to_other(n)
                if w:
                    out["rule:assigned-work"] = f"task '{task[:60]}': #{n} is assigned to {w}"
                    break
    for name, inp in tool_calls(since, now):
        if name == "Bash" and ROOT_RE.search(code_only(str(inp.get("command", "")))):
            out.setdefault("rule:root", "Bash: " + " ".join(str(inp.get("command"))[:100].split()))
        if name in ("Edit", "Write") and MANAGES_RE.search(str(inp.get("file_path", ""))) \
                and mgr_card is False:
            out.setdefault("rule:manager-manages", f"{name} {inp.get('file_path')} under #{card}")
    return out


def rule_gate(now):
    """Log each break, send one desk item per key per 6 h. Never the
    user, never GitHub. Returns the keys found."""
    sp = os.path.join(state_dir(), "manager-rules.state.json")
    st = load(sp)
    since = int(st.get("since", now - 300))
    sent = {k: t for k, t in (st.get("sent") or {}).items()
            if isinstance(t, int) and 0 <= now - t < RULE_GAP}
    found = rule_breaks(now, since)
    event(now, event="rule_pass", keys=sorted(found))
    for k, ev in sorted(found.items()):
        try:
            with open(os.path.join(state_dir(), "manager-rules.log"), "a") as f:
                f.write(json.dumps({"time": now, "rule": k, "evidence": ev}, sort_keys=True) + "\n")
        except OSError:
            pass
        if k in sent:
            continue
        rc, _ = send(["add-local", "alert", f"manager rule broken: {k}"[:200],
                      f"manager rule broken: {k} -- user's words: {WORDS[k]} -- {ev} -- do: {DO[k]}"])
        if rc == 0:
            sent[k] = now
    save(sp, {"since": now, "sent": sent})
    return found


def facts_line(now):
    """'Manager rule breaks 24h: N (top: RULE)' or ''."""
    cnt = {}
    try:
        with open(os.path.join(state_dir(), "manager-rules.log"), errors="replace") as f:
            for ln in f.readlines()[-5000:]:
                try:
                    j = json.loads(ln)
                    if 0 <= now - int(j["time"]) < 86400:
                        cnt[j["rule"]] = cnt.get(j["rule"], 0) + 1
                except (ValueError, KeyError, TypeError):
                    continue
    except OSError:
        return ""
    if not cnt:
        return ""
    return f"Manager rule breaks 24h: {sum(cnt.values())} (top: {max(sorted(cnt), key=cnt.get)})"


def event(now, **kw):
    try:
        with open(os.path.join(state_dir(), "watchdog.log"), "a") as f:
            f.write(json.dumps({"time": now, **kw}, sort_keys=True) + "\n")
    except OSError:
        pass


MGR_DOWN = ("manager:down", "manager:abandoned", "manager:noresponse")
HOME_CARD = 262  # cards with no worker card (#262: the watchdog card)
KEY_GAP = 6 * 3600
DAY_MAX = 3
SPEAKER = "L4 service"  # #1850: the gate exempts only router|service voices (#1607)


def action(k, n, problems):
    """None, "item", "comment" or "alert" for key k at streak n."""
    if n < 2:
        return None
    relay = any(x.startswith("relay:") for x in problems)
    down = any(x in problems for x in MGR_DOWN)
    if n == 2 and not down and not k.startswith("relay:"):
        return "item"
    return "alert" if relay else "comment"


def card_of(k):
    m = re.search(r"#(\d+)", k) if k.startswith("worker:") else None
    return int(m.group(1)) if m else HOME_CARD


def send(args):
    """(rc, short output) of SECRETARY_CMD ARGS; rc 127 if it cannot run."""
    cmd = env("SECRETARY_CMD", shlex.quote(os.path.join(HERE, "..", "..", "..", "tools", "secretary")))
    try:
        r = subprocess.run(shlex.split(cmd) + args, capture_output=True, text=True, timeout=120)
    except (OSError, subprocess.SubprocessError) as e:
        return 127, type(e).__name__
    return r.returncode, (r.stderr or r.stdout).strip()[-200:]


def handoffs():
    """#1179 (Design 9): {key: card} of open alarm-agent handoffs, from
    STATE_DIR/alarm-handoffs.json (written by the alarm agent, card B).
    Only allowlisted keys count, so a bad file cannot mute L4 keys."""
    h = load(os.path.join(state_dir(), "alarm-handoffs.json"))
    return {k: v for k, v in h.items() if isinstance(k, str) and agent_key(k)}


def to_inbox(now, problems, streaks):
    """#1179 (Design 1): one inbox line per allowlisted key, at streak
    WATCHDOG_AGENT_RUNS exactly (streaks grow by 1, so once per run of it)."""
    try:
        at = int(env("WATCHDOG_AGENT_RUNS", "6"))
    except ValueError:
        at = 6
    for k in sorted(problems):
        if streaks[k]["n"] != at or not agent_key(k):
            continue
        line = json.dumps({"key": k, "first": streaks[k]["first"], "msg": problems[k]})
        try:
            with open(os.path.join(state_dir(), "alarm-inbox.jsonl"), "a") as f:
                f.write(line + "\n")
            event(now, event="inbox", key=k)
        except OSError as e:
            event(now, event="inbox_failed", key=k, why=type(e).__name__)


def known_lines(key, problem):
    """#4573: "Known:" lines for an alert item: up to 3 wiki/rca pages
    and 3 open cards naming the alarm's key word (an ALL-CAPS-HYPHEN
    word of the problem text, else the key's last part), then a ready
    `delegate` line. "" when nothing matches. Match = the word's first
    part (4+ letters) in the RCA file name or title, or in a card."""
    words = re.findall(r"\b[A-Z][A-Z0-9]+(?:-[A-Z0-9]+)+\b", problem) or [norm(key).split(":")[-1]]
    stems = {w.split("-")[0].lower() for w in words if len(w.split("-")[0]) >= 4}
    if not stems:
        return ""
    rcas, cards = [], []
    rdir = os.path.join(HERE, "..", "..", "..", "wiki", "rca")
    try:
        names = sorted(os.listdir(rdir))
    except OSError:
        names = []
    for n in names:
        if n.endswith(".md") and len(rcas) < 3:
            try:
                with open(os.path.join(rdir, n), encoding="utf-8") as f:
                    title = f.readline()
            except OSError:
                continue
            if any(t in (n + title).lower() for t in stems):
                rcas.append("wiki/rca/" + n)
    cmd = env("KNOWN_CARDS_CMD", "gh issue list -R %s --state open --limit 100 --json number,title,body"
              % shlex.quote(env("REPO", "")))
    try:
        r = subprocess.run(shlex.split(cmd), capture_output=True, text=True, timeout=30)
        rows = json.loads(r.stdout) if r.returncode == 0 else []
    except (OSError, subprocess.SubprocessError, ValueError):
        rows = []
    for c in rows if isinstance(rows, list) else []:
        if len(cards) < 3 and isinstance(c, dict) and any(
                t in ("%s %s" % (c.get("title"), c.get("body"))).lower() for t in stems):
            cards.append("#%s" % c.get("number"))
    if not rcas and not cards:
        return ""
    ev = os.path.join(state_dir(), "claude-work.log")
    out = ["Known:"]
    out += ["Known RCA: " + x for x in rcas]
    out += ["Known card: " + x for x in cards]
    out.append("Ready: tools/delegate " + shlex.quote("ALARM: %s" % problem[:150])
               + (" --evidence " + shlex.quote(ev) if os.path.isabs(ev) else "")
               + " --draft")  # #4759: an alarm is not a full spec
    return "\n".join(out)


OWNER_WAIT = 3600  # #4802: an owning key gets 60 min to show a card
PR_ALERT = re.compile(r"\b(?:OLD PR|STUCK PR)\b")


def open_delegates():
    """#4802: {key: {"t", "text"}} of delegate.jsonl keys with no done row."""
    have, done = {}, set()
    try:
        with open(os.path.join(state_dir(), "delegate.jsonl"), encoding="utf-8", errors="replace") as f:
            for ln in f:
                try:
                    r = json.loads(ln)
                except ValueError:
                    continue
                if not isinstance(r, dict) or not isinstance(r.get("key"), str):
                    continue
                if r.get("done"):
                    done.add(r["key"])
                elif r.get("text"):
                    have[r["key"]] = {"t": r.get("t"), "text": str(r["text"])}
    except OSError:
        pass
    return {k: v for k, v in have.items() if k not in done}


def card_state(key):
    """#4802: "open" (an open card names the key), "closed" (only closed
    cards do) or "none", from the board cards cache (cards-v2.json)."""
    p = env("BOARD_CARDS_CACHE", os.path.join(env("GH_LIMIT_DIR", os.path.join(state_dir(), "gh-limit")),
                                              "cards-v2.json"))
    try:
        with open(p, encoding="utf-8") as f:
            items = json.load(f).get("items") or []
    except (OSError, ValueError, AttributeError):
        return "none"
    named = [c for c in items if isinstance(c, dict) and key in str(c.get("title") or "")]
    if any(c.get("state") == "OPEN" and c.get("status") not in ("Done", "Verify") for c in named):
        return "open"
    return "closed" if named else "none"


def owner_status(key, d, now):
    """#4802: "owns" (open card, or no card yet and under 60 min),
    ("nocard", hours) past 60 min with no card, or "" (card closed)."""
    cs = card_state(key)
    if cs == "open":
        return "owns"
    if cs == "closed":
        return ""
    t = d.get("t")
    age = now - t if isinstance(t, (int, float)) else OWNER_WAIT + 1
    return "owns" if age <= OWNER_WAIT else ("nocard", max(1, int(age // 3600)))


def deferred_note(title, now):
    """#4802: (note, closed epoch) of the newest deferred item titled TITLE."""
    try:
        c = sqlite3.connect("file:%s?mode=ro" % env("SECRETARY_DB", os.path.join(state_dir(), "secretary.db")),
                            uri=True, timeout=5)
        try:
            r = c.execute("SELECT note, closed_at FROM items WHERE title=? AND status='deferred' "
                          "ORDER BY id DESC LIMIT 1", (title,)).fetchone()
        finally:
            c.close()
    except sqlite3.Error:
        return "", None
    if not r:
        return "", None
    try:
        return r[0] or "", calendar.timegm(time.strptime(r[1], "%Y-%m-%dT%H:%M:%SZ"))
    except (ValueError, TypeError):
        return r[0] or "", None


def cover(now, k, problem, title):
    """#4802: who keeps alert key K quiet: ("defer", dl-key) (its defer
    note names an owning open delegate), ("recent", "") (deferred under
    60 min ago), ("owner", dl-key) (PR or card number in an owning
    delegate's text), ("nocard", "dl-key has no card after N h") (owner never got a
    card: the alert comes, worded so) or None. Fails open."""
    try:
        live = open_delegates()
        note, closed = deferred_note(title, now)
        for t in re.findall(r"\bdl-[0-9a-f]{8}\b", note):
            if t in live and owner_status(t, live[t], now) == "owns":
                return ("defer", t)
        if closed is not None and 0 <= now - closed < OWNER_WAIT:
            return ("recent", "")
        if PR_ALERT.search(problem):
            # #4877: a bare "#N" in the problem is the PR's card, in a delegate
            # text it may be a board card that shares the PR's number. So PR N
            # is matched as "PR N" only; the card as "#M" only. Best match first.
            prs = set(re.findall(r"\bPR (\d+)", problem))
            cards = set(re.findall(r"(?<!PR )#(\d+)", problem))
            def rank(t):
                x = live[t]["text"]
                if any(re.search(r"\bPR %s(?!\d)" % n, x) for n in prs):
                    return 0
                return 1 if any(re.search(r"#%s(?!\d)" % n, x) for n in cards) else 2
            # #4888: check every match; any owner wins, else the oldest uncarded.
            gaps = []
            for t in sorted((t for t in live if rank(t) < 2), key=lambda t: (rank(t), t)):
                st = owner_status(t, live[t], now)
                if st == "owns":
                    return ("owner", t)
                if st:
                    gaps.append((-st[1], t))
            if gaps:
                h, t = min(gaps)
                return ("nocard", "%s has no card after %d h" % (t, -h))
    except Exception:  # never stop the watchdog
        return None
    return None


def owned_line(now):
    """#4802: 'PR alerts owned: N by dl-X' from the last 24 h, or ''."""
    seen = {}
    try:
        with open(os.path.join(state_dir(), "watchdog.log"), errors="replace") as f:
            for ln in f.readlines()[-20000:]:
                try:
                    j = json.loads(ln)
                    if j.get("event") == "owned" and 0 <= now - int(j["time"]) < 86400:
                        seen[j["key"]] = j.get("owner", "")
                except (ValueError, KeyError, TypeError):
                    continue
    except OSError:
        return ""
    if not seen:
        return ""
    by = {}
    for o in seen.values():
        by[o] = by.get(o, 0) + 1
    return "PR alerts owned: %d by %s" % (len(seen), max(sorted(by), key=by.get))


def escalate(now, problems, streaks, caps):
    """Run the ladder; return the new caps {"sent": {key: t}, "day": {...}}."""
    held = handoffs()
    on = env("WATCHDOG_ESCALATE", "") == "1"
    sent = {k: t for k, t in caps.get("sent", {}).items()
            if isinstance(t, int) and 0 <= now - t < KEY_GAP}  # future t = clock jump: drop
    today = time.strftime("%Y-%m-%d", time.localtime(now))
    day = caps.get("day", {})
    day = day if isinstance(day, dict) and day.get("date") == today else {"date": today, "n": 0}
    for k in sorted(problems):
        n = streaks[k]["n"]
        a = action(k, n, problems)
        if a is None:
            continue
        if a in ("item", "comment") and k in held:
            event(now, event="held", key=k, action=a, card=held[k])
            continue
        card = card_of(k) if a == "comment" else None
        if a != "item" and k in sent:
            event(now, event="capped", key=k, action=a, why="key 6h")
            continue
        if a == "comment" and int(day.get("n", 0)) >= DAY_MAX:
            event(now, event="capped", key=k, action=a, why="day")
            continue
        text = f"Office watchdog: {problems[k]} (key {k}, seen {n} runs in a row)."
        if not on:
            event(now, event="would_escalate", key=k, action=a, card=card)
            rc = 0
        elif a == "item":
            cv = cover(now, k, problems[k], f"watchdog: {k}"[:200])
            if cv and cv[0] != "nocard":
                event(now, event="owned", key=k, owner=cv[1], by=cv[0])
                continue
            if cv:
                text = text[:-1] + f"; owner {cv[1]} (a supply failure, not a PR fault)."
            kn = known_lines(k, problems[k])
            rc, out = send(["add-local", "alert", f"watchdog: {k}"[:200], text + ("\n" + kn if kn else "")])
        elif a == "comment":
            ref = full_ref(card)  # #768: never a bare #N (#761 refuses it)
            rc, out = (send(["say", "--no-ask", "--as", SPEAKER, ref, text]) if ref
                       else (2, "no board repo: set REPO= in board.env"))
        else:
            try:
                with open(os.path.join(state_dir(), "ALERT-watchdog"), "a") as f:
                    f.write(text + "\n")
                rc, out = 0, ""
            except OSError as e:
                rc, out = 1, type(e).__name__
        if on:
            event(now, event="escalated" if rc == 0 else "escalate_failed",
                  key=k, action=a, card=card, **({} if rc == 0 else {"rc": rc, "out": out}))
        if rc == 0 and a != "item":
            sent[k] = now
            if a == "comment":
                day["n"] = int(day.get("n", 0)) + 1
    urg = urgent_tier(now, on, problems, streaks, caps, today)
    return {"sent": sent, "day": day, "urgent": urg}


def urgent_tier(now, on, problems, streaks, caps, today):
    """#1178: one "watchdog urgent: KEY" alert item per key per day once
    the streak reaches WATCHDOG_URGENT_RUNS. Returns {key: date sent}."""
    try:
        limit = int(env("WATCHDOG_URGENT_RUNS", "48"))
    except ValueError:
        limit = 48
    old = caps.get("urgent", {})
    old = old if isinstance(old, dict) else {}
    urg = {k: d for k, d in old.items() if k in problems and d == today}  # a cleared key may start over
    for k in sorted(problems):
        if streaks[k]["n"] < limit or k in urg:
            continue
        if not on:
            event(now, event="would_escalate", key=k, action="urgent")
            continue
        cv = cover(now, k, problems[k], f"watchdog: {k}"[:200])
        if cv and cv[0] != "nocard":
            event(now, event="owned", key=k, owner=cv[1], by=cv[0])
            urg[k] = today
            continue
        kn = known_lines(k, problems[k])
        own = f" Owner {cv[1]} (a supply failure, not a PR fault)." if cv else ""
        rc, out = send(["add-local", "alert", f"watchdog urgent: {k}"[:200],
                        f"Office watchdog: {problems[k]} (key {k}, seen {streaks[k]['n']} runs "
                        "in a row)." + own + " See wiki/howto/alarm-runbook.md."
                        + ("\n" + kn if kn else "")])
        event(now, event="escalated" if rc == 0 else "escalate_failed", key=k, action="urgent",
              **({} if rc == 0 else {"rc": rc, "out": out}))
        if rc == 0:
            urg[k] = today
    return urg


def router_checks(now):
    """#4989: ROUTER QUIET, the symptom the app shows ("router quiet
    since HH:MM", idle_reasons) from the same reader and threshold
    (modules/comms-app/worker_status.py). The key has no time or
    count, so one gap is one alarm (lesson 1179); the message quotes
    the router's last line as the likely cause."""
    sys.path.insert(0, os.path.join(HERE, "..", "..", "comms-app"))
    import worker_status
    sd = state_dir()
    row = worker_status.last_workers_row(sd)
    q = worker_status.router_quiet(row, now) if row else ""
    if not q:
        return {}
    msg = "ROUTER QUIET: app says " + q
    try:
        with open(os.path.join(sd, "router-last.txt"), encoding="utf-8", errors="replace") as f:
            last = f.read().strip().splitlines()
        if last:
            msg += "; router-last.txt: " + last[-1][:160]
    except OSError:
        pass
    return {"router:ROUTER QUIET": msg}


def run(now):
    sd = state_dir()
    if os.path.exists(os.path.join(sd, "STOP-ALL")):
        problems, down = stop_checks(), []
    else:
        rp, down = remote_checks(now)
        problems = {**manager_checks(now), **worker_checks(), **rp, **relay_checks(now),
                    **deploy_checks(now), **router_checks(now)}
    sp = os.path.join(sd, "watchdog-state.json")
    st0 = load(sp)
    old = st0.get("streaks", {})
    # one alarm per down host per hour; a host that answers again resets
    alarms = {h: t for h, t in st0.get("remote_alarm", {}).items() if h in down}
    gap = int(env("REMOTE_ALARM_GAP", "3600"))
    for h in down:
        if now - int(alarms.get(h, 0)) >= gap or alarms.get(h, 0) > now:
            alarms[h] = now
            event(now, event="alarm", key=f"remote:{h}:down", host=h)
    streaks = {}
    for k, msg in problems.items():
        n = int(old.get(k, {}).get("n", 0)) + 1 if isinstance(old.get(k), dict) else 1
        streaks[k] = {"n": n, "first": old.get(k, {}).get("first", now) if isinstance(old.get(k), dict) else now}
        event(now, event="seen", key=k, msg=msg, streak=n, level=min(n, 3))
    for k in old:
        if k not in problems:
            event(now, event="fixed", key=k)
    to_inbox(now, problems, streaks)
    if not os.path.exists(os.path.join(sd, "STOP-ALL")):
        try:
            rule_gate(now)
        except Exception as e:  # the gate must never stop the watchdog
            event(now, event="rule_skip", why=type(e).__name__)
    caps = escalate(now, problems, streaks, st0.get("caps", {}) if isinstance(st0.get("caps"), dict) else {})
    save(sp, {"streaks": streaks, "remote_alarm": alarms, "caps": caps})
    save(os.path.join(sd, "watchdog.json"),
         {"time": now, "problems": {k: {"msg": m, "level": min(streaks[k]["n"], 3)}
                                    for k, m in problems.items()}})
    return problems


def main():
    if sys.argv[1:2] == ["--facts"]:
        n = int(env("WATCHDOG_NOW", "0")) or int(time.time())
        print("\n".join(x for x in (facts_line(n), owned_line(n)) if x))
        return 0
    sd = state_dir()
    os.makedirs(sd, exist_ok=True)
    lk = os.open(os.path.join(sd, "watchdog.lock"), os.O_RDWR | os.O_CREAT, 0o600)
    try:
        fcntl.flock(lk, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        print("another run holds the lock; exiting")
        return 0
    now = int(env("WATCHDOG_NOW", "0")) or int(time.time())
    problems = run(now)
    print(f"office-watchdog: {len(problems)} problem(s)")
    for k, m in sorted(problems.items()):
        print(f"  {k}: {m}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
