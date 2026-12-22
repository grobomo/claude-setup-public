#!/usr/bin/env python3
"""deadline_hub: tools/deadline with a hub mirror and a local fallback (#1909, plan rebuild-phase-2 step 6).

The local store (modules/comms-app/deadline_push.py) stays the source of the
phone alerts, so a hub outage never stops a push. When HUB_SOCK is set, each
deadline is also mirrored into the hub (POST /deadlines, note = text); `done`
fires it there. Hub down or refusing: one warning line, local result kept,
exit 0; the next `import` catches up.

usage: deadline_hub.py add|done|list|tick ...   (as deadline_push.py) | import
env: HUB_SOCK (Unix socket; unset = local only), HUB_TOKEN (default "deadline")
`import` sends every local deadline with no hub id. Idempotency-Key
"deadline-ID-WHEN" means a repeat, or a crash between send and save, makes
no second hub row.
"""
import http.client, json, os, socket, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "comms-app"))
import deadline_push as dp  # noqa: E402


class HubError(Exception):
    pass


class _Conn(http.client.HTTPConnection):
    def __init__(self, path):
        super().__init__("hub", timeout=5)
        self._path = path

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(5)
        self.sock.connect(self._path)


def call(sock, method, path, body=None, key=None):
    h = {"X-Agent-Token": os.environ.get("HUB_TOKEN", "deadline"), "Content-Type": "application/json"}
    if key:
        h["Idempotency-Key"] = key
    c = _Conn(sock)
    try:
        c.request(method, path, body=None if body is None else json.dumps(body), headers=h)
        r = c.getresponse()
        raw = r.read()
    except (OSError, http.client.HTTPException) as e:
        raise HubError("%s %s: %s" % (method, path, e))
    finally:
        c.close()
    try:
        data = json.loads(raw) if raw else {}
    except ValueError:
        raise HubError("%s %s: bad JSON" % (method, path))
    if r.status >= 400:
        raise HubError("%s %s: HTTP %s" % (method, path, r.status))
    return data


def push_item(sock, it):
    """Mirror one local item; returns the hub id."""
    body = {"due_at": int(it["when"]), "note": it["text"]}
    if it.get("card"):
        body["task_id"] = "card-%s" % it["card"]
    r = call(sock, "POST", "/deadlines", body, "deadline-%s-%d" % (it["id"], int(it["when"])))
    return r["id"]


def sync(sock, now=None):
    """Send items with no hub id; fire the hub row of a done item. Returns the count sent."""
    d = dp._load("deadlines.json", {"next": 1, "items": []})
    sent = 0
    for it in d["items"]:
        if not it.get("hub_id"):
            it["hub_id"] = push_item(sock, it)
            dp._save("deadlines.json", d)  # save per item: a later failure keeps earlier ids
            sent += 1
        if it["done"] is not None and not it.get("hub_fired"):
            # journal first: the bell skips a fire with this entry (#1917)
            try:
                call(sock, "POST", "/journal", {"task": "deadline", "type": "done",
                                                "body": {"deadline_id": it["hub_id"]}})
            except HubError as e:
                # no marker, no fire: the bell must never see a fire without it.
                # hub_fired stays unset, so the next sync retries; go on with the rest.
                print("deadline: journal failed, fire skipped (%s)" % e, file=sys.stderr)
                continue
            try:
                call(sock, "POST", "/deadlines/%s/fire" % it["hub_id"], {})
            except HubError as e:
                if "HTTP 409" not in str(e):  # already fired is fine
                    raise
            it["hub_fired"] = True
            dp._save("deadlines.json", d)
    return sent


def try_sync(sock):
    try:
        return sync(sock)
    except (HubError, KeyError) as e:
        print("deadline: hub unavailable, kept local (%s)" % e, file=sys.stderr)
        return 0


def main(argv):
    sock = os.environ.get("HUB_SOCK")
    if argv[:1] == ["import"] and len(argv) == 1:
        if not sock:
            print("deadline: import needs HUB_SOCK", file=sys.stderr)
            return 2
        try:
            print("imported %d" % sync(sock))
        except (HubError, KeyError) as e:
            print("deadline: %s" % e, file=sys.stderr)
            return 1
        return 0
    rc = dp.main(argv)
    if rc == 0 and sock and argv[:1] in (["add"], ["done"]):
        try_sync(sock)
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
