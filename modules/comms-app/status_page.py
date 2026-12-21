"""status_page.py: read-only hub status for the phone (#1842).

Reads the hub's GET /status (contract v4, #1820) over its Unix socket
and renders plain text, 38 columns max (wiki/ux-principles.md, Phone
first). Every good answer is saved as a mirror file; with the hub
down the page shows that mirror and its age. Never writes to the hub.
Env: HUB_SOCKET (socket path), HUB_TOKEN_FILE (file holding the
X-Agent-Token value; never shown). Unset: the page says so.
"""
import json, os, socket, time
from datetime import datetime
from zoneinfo import ZoneInfo

TZ = ZoneInfo("America/Chicago")  # the user reads Chicago time
WIDTH = 38
STALE = 900  # s: no hub event for 15 min = the clock looks stopped
MIRROR = "hub-status.json"  # under STATE


def _get(sock, token, timeout=3):
    """GET /status over the Unix socket; dict or raises OSError."""
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(timeout)
    try:
        s.connect(sock)
        s.sendall(("GET /status HTTP/1.1\r\nHost: hub\r\n"
                   "X-Agent-Token: %s\r\nConnection: close\r\n\r\n"
                   % token).encode())
        raw = b""
        while True:
            b = s.recv(65536)
            if not b:
                break
            raw += b
    finally:
        s.close()
    head, _, body = raw.partition(b"\r\n\r\n")
    parts = head.split(b" ", 2)
    if len(parts) < 2 or parts[1] != b"200":
        raise OSError("hub answered " + head[:40].decode("ascii", "replace"))
    try:
        j = json.loads(body)
    except ValueError:
        raise OSError("hub sent bad JSON")
    if not isinstance(j, dict):
        raise OSError("hub sent bad JSON")
    return j


def read_status(state, sock=None, token_file=None):
    """(status dict or None, mirror age in s or None, error text)."""
    sock = sock or os.environ.get("HUB_SOCKET", "")
    token_file = token_file or os.environ.get("HUB_TOKEN_FILE", "")
    mp = os.path.join(state, MIRROR)
    err = ""
    if not sock:
        err = "Hub not set up yet"
    else:
        try:
            token = ""
            if token_file:
                with open(token_file, encoding="utf-8") as f:
                    token = f.read().strip()
            j = _get(sock, token)
            os.makedirs(state, exist_ok=True)
            tmp = mp + ".tmp"
            with open(tmp, "w", encoding="utf-8") as f:
                json.dump(j, f)
            os.replace(tmp, mp)
            return j, None, ""
        except OSError:
            err = "Hub not answering"  # no detail: may hold a path
    try:
        with open(mp, encoding="utf-8") as f:
            j = json.load(f)
        return j, max(0, int(time.time() - os.path.getmtime(mp))), err
    except (OSError, ValueError):
        return None, None, err


def _ago(s):
    s = int(s)
    if s < 120:
        return "%d s ago" % s
    if s < 7200:
        return "%d min ago" % (s // 60)
    return "%d h ago" % (s // 3600)


def _clock(t):
    return datetime.fromtimestamp(t, TZ).strftime("%H:%M %Z")


def _cut(line):
    return line if len(line) <= WIDTH else line[:WIDTH - 3] + "..."


def render_text(j, age, err):
    """Lines of at most 38 columns."""
    out = []
    if j is None:
        return (err or "No hub data") + "\nNo saved copy yet."
    # hub clock; a saved copy has aged since it was taken
    now = j.get("now", time.time()) + (age or 0)
    if age is None:
        out.append("Hub: answering")
    else:
        out.append("Hub: NOT answering")
        out.append("Saved copy from " + _ago(age))
    t = j.get("last_tick_at")
    if t is None:
        out.append("Last tick: none yet")
    else:
        late = now - t
        out.append("Last tick: " + _clock(t))
        out.append(" " + _ago(max(0, late))
                   + (", STALE" if late > STALE else ""))
    lag = j.get("sync_lag")
    out.append("Board sync lag: " + (
        "not set up" if lag is None else "%d s" % lag))
    out.append("Tasks: %d ready, %d claimed" % (
        j.get("tasks_ready", 0), j.get("tasks_claimed", 0)))
    out.append(" %d done" % j.get("tasks_done", 0))
    out.append("Workers: %d busy, %d free" % (
        j.get("slots_busy", 0), j.get("slots_free", 0)))
    dl = j.get("deadlines_due") or []
    out.append("Deadlines next 24 h: %d" % len(dl))
    for d in dl:
        out.append(" " + _clock(d.get("due_at", 0)) + " "
                   + (d.get("note") or d.get("id", "")))
    cs = j.get("cases_open") or []
    out.append("Open cases: %d" % len(cs))
    for c in cs:
        out.append(" " + (c.get("text") or c.get("kind") or c.get("id", ""))
                   + (" (" + c["owner"] + ")" if c.get("owner") else ""))
    return "\n".join(_cut(x) for x in out)
