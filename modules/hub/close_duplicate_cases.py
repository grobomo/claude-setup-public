"""Close open hub cases that repeat: same kind and text, no fingerprint (#2677).

Usage: python3 -I close_duplicate_cases.py [--apply]
Reads GET /cases. Groups cases that are not closed and have no
fingerprint by (kind, text). In a group of two or more it keeps the
newest (latest opened_at, then latest in list order) and closes the
rest with resolution "duplicate of c-N". Default is a dry run: it
prints one count line per group and closes nothing. A case with a
fingerprint is never touched. Socket: HUB_SOCKET, token: client_env.
"""
import http.client, json, os, socket, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import client_env  # noqa: E402


class _Conn(http.client.HTTPConnection):
    def __init__(self, path):
        super().__init__("hub", timeout=10)
        self._path = path

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(10)
        self.sock.connect(self._path)


def call(sock, method, path, tok, body=None):
    c = _Conn(sock)
    try:
        c.request(method, path, body=None if body is None else json.dumps(body),
                  headers={"X-Agent-Token": tok, "Content-Type": "application/json"})
        r = c.getresponse()
        raw = r.read()
        if r.status >= 300:
            raise OSError("hub answered %d for %s" % (r.status, path))
        return json.loads(raw) if raw else {}
    finally:
        c.close()


def plan(cases):
    """Return [(kind, text, keep_id, [close_ids])] for groups of 2+."""
    groups = {}
    for i, c in enumerate(cases):
        if c.get("state") == "closed" or c.get("fingerprint"):
            continue
        groups.setdefault((c["kind"], c["text"]), []).append((c.get("opened_at", 0), i, c["id"]))
    out = []
    for (kind, text), g in groups.items():
        if len(g) < 2:
            continue
        g.sort()
        out.append((kind, text, g[-1][2], [x[2] for x in g[:-1]]))
    return out


def main(argv):
    apply = "--apply" in argv
    if [a for a in argv if a != "--apply"]:
        print("usage: close-duplicate-hub-cases [--apply]", file=sys.stderr)
        return 2
    try:
        sock, tok = client_env.socket_path(), client_env.token()
        cases = call(sock, "GET", "/cases", tok)["cases"]
        total = 0
        for kind, text, keep, close in plan(cases):
            print("%s: %d duplicates, keep %s: %.40r" % (kind, len(close), keep, text))
            if apply:
                for cid in close:
                    call(sock, "POST", "/cases/%s/close" % cid, tok,
                         {"resolution": "duplicate of %s" % keep})
                    total += 1
        print("closed %d" % total if apply else "dry run: nothing closed (use --apply)")
    except (OSError, client_env.ClientEnvError) as e:
        print("close-duplicate-hub-cases: %s" % e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
