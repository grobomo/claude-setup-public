#!/usr/bin/env python3
"""doing_hub_note.py "#N phrase": add one hub journal note (#2276).

Best effort, called by tools/doing after the task line is set. Needs
HUB_SOCKET and a line starting #N. Finds the hub task whose payload.key
is board-card-N (GET /tasks); none: quiet skip. Then POST /journal
{task, type: note, body: {text: LINE}}. Always exits 0; any failure
prints one warning line to stderr.
"""
import http.client, json, os, re, socket, sys

R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(R, "modules", "hub"))


class _Conn(http.client.HTTPConnection):
    def __init__(self, path):
        super().__init__("hub", timeout=3)
        self._path = path

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(3)
        self.sock.connect(self._path)


def call(sock, method, path, tok, body=None):
    c = _Conn(sock)
    try:
        c.request(method, path, body=None if body is None else json.dumps(body),
                  headers={"X-Agent-Token": tok, "Content-Type": "application/json"})
        r = c.getresponse()
        raw = r.read()
        if r.status >= 300:
            raise OSError("hub answered %d" % r.status)
        return json.loads(raw) if raw else {}
    finally:
        c.close()


def main(line, sock):
    m = re.match(r"#([0-9]+)", line)
    if not sock or not m:
        return
    import client_env
    tok = client_env.token()
    key = "board-card-" + m.group(1)
    for t in call(sock, "GET", "/tasks", tok).get("tasks", []):
        if (t.get("payload") or {}).get("key") == key:
            call(sock, "POST", "/journal", tok,
                 {"task": t["id"], "type": "note", "body": {"text": line}})
            return


if __name__ == "__main__":
    try:
        main(" ".join(sys.argv[1:]).strip(), os.environ.get("HUB_SOCKET", ""))
    except Exception as e:  # best effort: never change doing's exit code
        print("doing: hub note skipped (%s)" % type(e).__name__, file=sys.stderr)
    sys.exit(0)
