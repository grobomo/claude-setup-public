"""post_chat_handoff_to_hub.py: the receptionist's chat hand-off as a hub message (#2752, part of #1728).

Master plan section 10, Phase 5. Instead of `secretary add-local chat`,
the hand-off goes to the hub (contract modules/hub/contract/hub-api.json):
  1. POST /tasks      a secretary task (title, payload: kind, body, target)
  2. POST /deadlines  its due time (now + DUE_S)
  3. POST /messages   to "secretary", type "chat-handoff", body = task id
Socket and token come from modules/hub/client_env.py. Each POST has an
Idempotency-Key from one hash of the hand-off, so a retry makes no copy.
post() returns the task id, or None on any failure (no socket, no token,
hub down, refusal): the caller then runs the add-local fallback. Never
raises, never prints the token.
"""
import hashlib, http.client, json, os, socket, sys, time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "hub"))
import client_env  # noqa: E402

DUE_S = 15 * 60  # the secretary should act on a chat within 15 min
TO, TYPE = "secretary", "chat-handoff"


class _Conn(http.client.HTTPConnection):
    def __init__(self, path, timeout):
        super().__init__("hub", timeout=timeout)
        self._path = path

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(self.timeout)
        self.sock.connect(self._path)


def _call(sock, tok, path, body, key, timeout):
    c = _Conn(sock, timeout)
    try:
        c.request("POST", path, body=json.dumps(body),
                  headers={"X-Agent-Token": tok, "Content-Type": "application/json",
                           "Idempotency-Key": key})
        r = c.getresponse()
        data = r.read()
    finally:
        c.close()
    if r.status not in (200, 201):
        raise ValueError("hub %s: HTTP %d" % (path, r.status))
    return json.loads(data or b"{}")


def post(title, body, target, now=None, timeout=3):
    """Task id on success, else None (the caller falls back to add-local)."""
    now = int(time.time() if now is None else now)
    key = hashlib.sha256((title + "\0" + body).encode("utf-8", "replace")).hexdigest()[:24]
    try:
        sock, tok = client_env.socket_path("HUB_SOCKET"), client_env.token()
        t = _call(sock, tok, "/tasks", {"title": title, "payload": {
            "kind": "chat", "target": target, "body": body}}, "chat-t-" + key, timeout)
        tid = t["id"]
        _call(sock, tok, "/deadlines", {"due_at": now + DUE_S, "task_id": tid,
                                        "note": "chat hand-off"}, "chat-d-" + key, timeout)
        _call(sock, tok, "/messages", {"to": TO, "type": TYPE, "body": tid},
              "chat-m-" + key, timeout)
        return tid
    except (OSError, ValueError, KeyError, TypeError, http.client.HTTPException,
            client_env.ClientEnvError):
        return None
