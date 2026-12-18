"""agents_view.py: the read-only Agents status view (#1220).

One block per agent, 38 columns. To add an agent, add one entry to
AGENTS: no other change. Never writes, never starts or stops anything.
A missing or unreadable journal shows "no data"; the agent stays.
Entry: name, dir (under STATE), every (seconds between timer runs),
inbox (optional dir whose file count is the inbox), busy (optional
file that exists while the agent runs).
"""
import json, os, re, time
from datetime import datetime
from zoneinfo import ZoneInfo

TZ = ZoneInfo("America/Chicago")  # the user reads Chicago time (CST/CDT)
AGENTS = [
    {"name": "ci", "dir": "roles/ci", "every": 600},
    {"name": "planner", "dir": "roles/planner", "every": 1800},
    {"name": "ux", "dir": "roles/ux", "every": 86400},
    {"name": "review", "dir": "roles/review", "every": 600},
    {"name": "alarm", "dir": "roles/alarm", "every": 300},
]
WIDTH = 38
JNAME = re.compile(r"\d{4}-\d\d-\d\d-\d{6}(?:-\d+)?\.json")


def _cst(t):
    return datetime.fromtimestamp(t, TZ).strftime("%H:%M")


def _zone(t):
    """Real abbreviation at time t: CST or CDT."""
    return datetime.fromtimestamp(t, TZ).strftime("%Z")


def _read(state, a):
    """Newest journal (mtime, dict) or None; never raises."""
    d = os.path.join(state, a["dir"], "journal")
    try:
        names = sorted(n for n in os.listdir(d) if JNAME.fullmatch(n))
        if not names:
            return None
        p = os.path.join(d, names[-1])
        with open(p, encoding="utf-8") as f:
            j = json.load(f)
        return (os.path.getmtime(p), j) if isinstance(j, dict) else None
    except (OSError, ValueError):
        return None


def _count(path):
    try:
        return len(os.listdir(path))
    except OSError:
        return None


def agent_view(a, state, now):
    """One agent -> dict: name, state, last, next, inbox, last_action,
    blockers (all strings; "no data" when the journal is unusable)."""
    r = _read(state, a)
    busy = a.get("busy") and os.path.exists(os.path.join(state, a["busy"]))
    inbox = _count(os.path.join(state, a["inbox"])) if a.get("inbox") else None
    out = {"name": a["name"], "state": "no data", "last": "", "next": "",
           "inbox": "n/a" if inbox is None else str(inbox), "zone": "",
           "cards_filed": "n/a",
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
    cf = j.get("cards_filed")
    if isinstance(cf, int) and not isinstance(cf, bool):
        out["cards_filed"] = str(cf)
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
