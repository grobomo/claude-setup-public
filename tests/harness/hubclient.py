"""hubclient (#1755): tiny stdlib HTTP-over-Unix-socket client for the harness."""
import http.client, json, socket


class _Conn(http.client.HTTPConnection):
    def __init__(self, path):
        super().__init__("localhost", timeout=10)
        self._path = path

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(10)
        self.sock.connect(self._path)


def call(sock, method, path, body=None, token="harness"):
    """Return (status, parsed JSON or None)."""
    c = _Conn(sock)
    data = None if body is None else json.dumps(body)
    c.request(method, path, body=data,
              headers={"X-Agent-Token": token, "Content-Type": "application/json"})
    r = c.getresponse()
    raw = r.read()
    c.close()
    try:
        return r.status, json.loads(raw) if raw else None
    except ValueError:
        return r.status, None
