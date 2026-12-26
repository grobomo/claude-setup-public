"""status_page.py: the read-only hub status view (#1842, Phase 6 5a).

Reads the hub's GET /status (contract: modules/hub/contract/hub-api.json)
over its unix socket and shows sync lag and last tick time, so the user
can tell at a glance whether the hub is alive. Hub down: shows the local
mirror (modules/clock/mirror.py) and its write time. Never writes.
Text lines are at most 38 columns.
"""
import http.client, json, os, socket, sys, time

# Card LU of #1728 (decision 0069): send the hub token, default the socket
# and mirror, so the page does not say DOWN while the hub is up.
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "hub"))
import client_env  # noqa: E402

DEFAULT_MIRROR = "/var/lib/clock/mirror.json"

TICK_EVERY = 900          # the clock timer runs every 15 min
STALE_AFTER = 2 * TICK_EVERY  # two missed ticks: say "stale"
WIDTH = 38


class _Conn(http.client.HTTPConnection):
    def __init__(self, path, timeout):
        super().__init__("hub", timeout=timeout)
        self._path = path

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(self.timeout)
        self.sock.connect(self._path)


def fetch_status(sock_path, timeout=3):
    """The /status dict, or None if the hub cannot be reached."""
    try:
        tok = client_env.token()  # never printed
        c = _Conn(sock_path, timeout)
        try:
            c.request("GET", "/status", headers={"X-Agent-Token": tok})
            r = c.getresponse()
            doc = json.loads(r.read().decode("utf-8"))
        finally:
            c.close()
        return doc if r.status == 200 and isinstance(doc, dict) else None
    except (OSError, ValueError, http.client.HTTPException,
            client_env.ClientEnvError, KeyError):
        return None


def read_mirror(path):
    try:
        with open(path, encoding="utf-8") as f:
            doc = json.load(f)
        return doc if isinstance(doc, dict) else None
    except (OSError, ValueError, TypeError):
        return None


def age_text(sec):
    sec = max(0, int(sec))
    if sec < 90:
        return "%ds" % sec
    if sec < 5400:
        return "%dm" % (sec // 60)
    if sec < 172800:
        return "%dh" % (sec // 3600)
    return "%dd" % (sec // 86400)


def status_view(sock_path, mirror_path, now=None):
    """Dict for the page and /api/status. now: local epoch seconds."""
    now = int(time.time() if now is None else now)
    sock_path = sock_path or client_env.socket_path("HUB_SOCKET")
    mirror_path = mirror_path or DEFAULT_MIRROR
    hub = fetch_status(sock_path)
    if hub is not None:
        v = {"hub": "up", "lag": hub.get("sync_lag"), "tick_at": hub.get("last_tick_at"),
             "tasks": [hub.get("tasks_ready", 0), hub.get("tasks_claimed", 0), hub.get("tasks_done", 0)],
             "deadlines": len(hub.get("deadlines_due") or []),
             "cases": [{"id": c.get("id"), "owner": c.get("owner")} for c in hub.get("cases_open") or []],
             "busy": hub.get("slots_busy", 0), "free": hub.get("slots_free", 0)}
        ref = hub.get("now", now)  # hub time: the tick time is on the hub clock
        v["tick_age"] = None if v["tick_at"] is None else ref - v["tick_at"]
        v["stale"] = v["tick_age"] is None or v["tick_age"] > STALE_AFTER
        return v
    m = read_mirror(mirror_path) if mirror_path else None
    v = {"hub": "down", "mirror": m is not None, "stale": True}
    if m is not None:
        w = m.get("written_at")
        v["mirror_age"] = None if not isinstance(w, int) else now - w
        v["cases"] = [{"id": c.get("id"), "owner": c.get("owner")} for c in m.get("open_cases") or []]
        v["tasks_running"] = len(m.get("running_tasks") or [])
    return v


def render_text(v):
    """Lines of at most 38 columns."""
    if v["hub"] == "up":
        t = ("none yet" if v["tick_age"] is None else age_text(v["tick_age"]) + " ago")
        out = ["Hub: up", "Sync lag: " + ("unknown" if v["lag"] is None else age_text(v["lag"])),
               "Last tick: %s%s" % (t, " (STALE)" if v["stale"] else "")]
        r, c, d = v["tasks"]
        out += ["Tasks: %d ready, %d claimed" % (r, c), "  %d done" % d,
                "Deadlines due in 24h: %d" % v["deadlines"],
                "Workers: %d busy, %d free" % (v["busy"], v["free"]),
                "Open cases: %d" % len(v["cases"])]
        out += ["  #%s %s" % (c.get("id"), c.get("owner") or "-") for c in v["cases"]]
    else:
        out = ["Hub: DOWN (no answer)"]
        if not v["mirror"]:
            out.append("No mirror file either.")
        else:
            a = v["mirror_age"]
            out += ["Showing the mirror, written",
                    "  " + ("at an unknown time" if a is None else age_text(a) + " ago"),
                    "Running tasks: %d" % v["tasks_running"],
                    "Open cases: %d" % len(v["cases"])]
            out += ["  #%s %s" % (c.get("id"), c.get("owner") or "-") for c in v["cases"]]
    return "\n".join(l[:WIDTH] for l in out)
