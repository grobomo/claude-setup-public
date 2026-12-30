"""chat_threads: which receptionist chat belongs to which card, and
which chat has a reply the user has not seen (#794, part of #563).

State is one small JSON file (mode 600): {"cards": {"7": SID},
"unread": {SID: unix time of the reply}}. Display data only: nothing
here is read by approval-queue or gsu.
"""
import json, os, re, tempfile, time

UUID = re.compile(r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}")


def load(path):
    try:
        with open(path, encoding="utf-8") as f:
            d = json.load(f)
        if isinstance(d, dict) and isinstance(d.get("cards"), dict) and isinstance(d.get("unread"), dict):
            return d
    except (OSError, ValueError):
        pass
    return {"cards": {}, "unread": {}}


def save(path, d):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path))
    with os.fdopen(fd, "w", encoding="utf-8") as o:
        json.dump(d, o)
    os.replace(tmp, path)  # mkstemp makes mode 600


def thread_of(d, n):
    """Chat session of card n, or "" (then the next question opens one)."""
    sid = d["cards"].get(str(n), "")
    return sid if UUID.fullmatch(sid or "") else ""


def reply(d, n, sid, now=None):
    """The receptionist answered a question on card n in session sid."""
    d["cards"][str(n)] = sid
    d["unread"][sid] = now if now is not None else time.time()


def seen(d, sid):
    """True when sid had an unread reply (it is cleared)."""
    return d["unread"].pop(sid, None) is not None


def summary(d):
    """{n: how many chats have an unread reply, sid: the newest one}."""
    u = {s: t for s, t in d["unread"].items() if UUID.fullmatch(s)}
    return {"n": len(u), "sid": max(u, key=u.get) if u else ""}


def quote_tag(who, at=""):
    """#4155 (RCA 0057 option G): the author tag the reply button puts
    after "> ", e.g. "[update, claude, 14:43 CST] ". Same text as quote()
    in the chat JS of serve-comms-app.py (a test keeps them equal)."""
    name = {"claude": "receptionist", "update": "update, claude"}.get(who, who)
    return "[%s] " % (name + (", " + at if at else ""))
