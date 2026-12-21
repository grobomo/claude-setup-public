"""hub_wake.py: the Wake tap's hub event (#1879, rebuild Phase 5-8 part 2).

A Wake tap still does today's action (wake-request file, claude-wake
.service). It ALSO writes one hub journal entry, task "wake", type
"wake" (POST /journal, contract modules/hub/contract/hub-api.json), so
the hub's `journal.added` event can start a dispatch at once
(modules/phase5/replies_live.py wake_dispatch). Best effort: no socket,
hub down or a refusal returns False and never raises, so the old wake
path is never blocked. Idempotency-Key "wake-NAME-TIME": a retry of the
same tap writes one entry.
"""
import http.client, json, os, socket

TASK = "wake"  # journal task id the dispatcher trigger looks for


class _Conn(http.client.HTTPConnection):
    def __init__(self, path, timeout):
        super().__init__("hub", timeout=timeout)
        self._path = path

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(self.timeout)
        self.sock.connect(self._path)


def write_wake(sock_path, name, now, timeout=2):
    """True if the hub took the Wake entry, else False (never raises)."""
    if not sock_path:
        return False
    body = {"task": TASK, "type": "wake", "body": {"name": name, "time": int(now)}}
    h = {"X-Agent-Token": os.environ.get("HUB_TOKEN", "comms-app"),
         "Content-Type": "application/json",
         "Idempotency-Key": "wake-%s-%d" % (name, int(now))}
    try:
        c = _Conn(sock_path, timeout)
        try:
            c.request("POST", "/journal", body=json.dumps(body), headers=h)
            r = c.getresponse()
            r.read()
        finally:
            c.close()
        return r.status in (200, 201)
    except (OSError, ValueError, http.client.HTTPException):
        return False
