"""agents_view.py: the read-only Agents status view (#1220).

One block per agent, 38 columns. To add an agent, add one entry to
AGENTS: no other change. Never writes, never starts or stops anything.
A missing or unreadable journal shows "no data"; the agent stays.
Entry (paths under STATE): name, every (seconds between timer runs)
and one last-run source: dir (journal/DATE.json or
DATE-HHMMSS.json files), log (JSON lines, newest line used) or stamp
(a file rewritten every run; time only). Optional: inbox (JSON lines;
entries without "triaged" count), filed (file-role-cards
proposals.jsonl; rows with today's Chicago date count), busy (a file
that exists while the agent runs).
"""
import json, os, re, time
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

try:
    TZ = ZoneInfo("America/Chicago")
except ZoneInfoNotFoundError:  # no tzdata: fixed CST, no DST
    TZ = timezone(timedelta(hours=-6), "CST")
AGENTS = [
    {"name": n, "dir": f"roles/{n}", "every": e,
     "inbox": f"roles/{n}/inbox.jsonl", "filed": f"roles/{n}/proposals.jsonl"}
    for n, e in (("ci", 600), ("planner", 1800), ("ux", 86400))
] + [
    # brief-manager-pr reopens run.lock every run; it keeps no journal.
    {"name": "review", "stamp": "review-agent/run.lock", "every": 600,
     "inbox": "review-agent/inbox.jsonl"},
    {"name": "alarm", "log": "alarm-agent/agent.log", "every": 300,
     "inbox": "alarm-inbox.jsonl"},
]
WIDTH = 38
JNAME = re.compile(r"\d{4}-\d\d-\d\d(?:-\d{6}(?:-\d+)?)?\.json")


def _cst(t):
    return datetime.fromtimestamp(t, TZ).strftime("%H:%M")


def _zone(t):
    """Real abbreviation at time t: CST or CDT."""
    return datetime.fromtimestamp(t, TZ).strftime("%Z")


def _jsonl(path):
    """Dict lines of a JSON-lines file, or None if unreadable."""
    try:
        with open(path, encoding="utf-8") as f:
            raw = f.read().splitlines()
    except OSError:
        return None
    out = []
    for line in raw:
        try:
            e = json.loads(line)
        except ValueError:
            continue
        if isinstance(e, dict):
            out.append(e)
    return out


def _read(state, a):
    """Newest run as (mtime, dict) or None; never raises."""
    try:
        if a.get("stamp"):
            return os.path.getmtime(os.path.join(state, a["stamp"])), {}
        if a.get("log"):
            p = os.path.join(state, a["log"])
            rows = _jsonl(p)
            if not rows:
                return None
            j = dict(rows[-1])
            j.setdefault("last_action", j.get("event", ""))
            return os.path.getmtime(p), j
        d = os.path.join(state, a["dir"], "journal")
        ps = [os.path.join(d, n) for n in os.listdir(d) if JNAME.fullmatch(n)]
        if not ps:
            return None
        # newest by mtime: DATE.json and DATE-HHMMSS.json do not sort
        # by name ("-" < ".").
        p = max(ps, key=lambda x: (os.path.getmtime(x), x))
        with open(p, encoding="utf-8") as f:
            j = json.load(f)
        return (os.path.getmtime(p), j) if isinstance(j, dict) else None
    except (OSError, ValueError):
        return None


def _inbox(path):
    rows = _jsonl(path)
    return None if rows is None else sum(1 for e in rows if not e.get("triaged"))


def _day(t):
    return datetime.fromtimestamp(t, TZ).date()


def _filed_today(path, now):
    """Rows of proposals.jsonl whose "t" (UTC ISO) is today in Chicago."""
    rows = _jsonl(path)
    if rows is None:
        return None
    n = 0
    for e in rows:
        try:
            t = datetime.strptime(str(e.get("t")), "%Y-%m-%dT%H:%M:%SZ")
        except ValueError:
            continue
        t = t.replace(tzinfo=ZoneInfo("UTC")).timestamp()
        n += _day(t) == _day(now)
    return n


def agent_view(a, state, now):
    """One agent -> dict: name, state, last, next, inbox, last_action,
    blockers (all strings; "no data" when the journal is unusable)."""
    r = _read(state, a)
    busy = a.get("busy") and os.path.exists(os.path.join(state, a["busy"]))
    inbox = _inbox(os.path.join(state, a["inbox"])) if a.get("inbox") else None
    filed = _filed_today(os.path.join(state, a["filed"]), now) if a.get("filed") else None
    out = {"name": a["name"], "state": "no data", "last": "", "next": "",
           "inbox": "n/a" if inbox is None else str(inbox), "zone": "",
           "cards_filed": "n/a" if filed is None else str(filed),
           "last_action": "", "blockers": []}
    if busy:
        out["state"] = "working"
    if r is None:
        return out
    t, j = r
    st = str(j.get("status", "")).lower()
    bl = [str(b) for b in j.get("blockers") or [] if b] if isinstance(j.get("blockers"), list) else []
    out["last"] = _cst(t)
    out["zone"] = _zone(t)
    out["next"] = _cst(t + a["every"])
    out["last_action"] = str(j.get("last_action", ""))
    out["blockers"] = bl
    if not busy:
        if bl or "stuck" in st or "fail" in st:
            out["state"] = "stuck"
        elif now - t > 3 * a["every"]:
            out["state"] = "off"
        else:
            out["state"] = "ok"
    return out


def agents_view(state, now=None, agents=None):
    now = time.time() if now is None else now
    return [agent_view(a, state, now) for a in (AGENTS if agents is None else agents)]


def render_text(views):
    """Plain text blocks, every line at most WIDTH characters."""
    lines = []
    for v in views:
        lines.append(f"{v['name']}: {v['state']}"[:WIDTH])
        if v["last"]:
            lines.append(f" last {v['last']} next {v['next']} {v['zone']}")
            lines.append(f" inbox {v['inbox']} filed {v['cards_filed']}")
            if v["last_action"]:
                lines.append(" " + v["last_action"][:WIDTH - 1])
            for b in v["blockers"]:
                lines.append(" ! " + b[:WIDTH - 3])
        lines.append("")
    return "\n".join(lines).rstrip("\n")
