"""oldmodel (#1792): base for the scenarios' old-model/ stand-ins.

A stand-in is a tiny in-memory server on the hub's socket that behaves as the
old system did (taken from the RCA record). A scenario must FAIL on it; that
proves the scenario tests the cause, not just the happy path.
usage from a model.py: oldmodel.serve(handle) where
handle(method, path, query, body, agent, state) -> (status, json)
"""
import argparse, http.server, json, os, socketserver
from urllib.parse import parse_qsl, urlsplit


def serve(handle):
    ap = argparse.ArgumentParser()
    ap.add_argument("--socket", required=True)
    sock = ap.parse_args().socket
    state = {"n": 0, "events": []}

    class H(http.server.BaseHTTPRequestHandler):
        def address_string(self):
            return "old-model"

        def log_message(self, *a):
            pass

        def go(self):
            u = urlsplit(self.path)
            n = int(self.headers.get("Content-Length") or 0)
            body = json.loads(self.rfile.read(n)) if n else None
            st, ans = handle(self.command, u.path, dict(parse_qsl(u.query)), body,
                             self.headers.get("X-Agent-Token", ""), state)
            data = json.dumps(ans).encode()
            self.send_response(st)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
        do_GET = do_POST = go

    class S(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
        daemon_threads = True

    if os.path.exists(sock):
        os.unlink(sock)
    S(sock, H).serve_forever()


def new_id(state, kind):
    state["n"] += 1
    return "%s%d" % (kind, state["n"])
