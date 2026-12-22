#!/usr/bin/env python3
"""hub (#1766): the real hub. HTTP/1.1 over a Unix socket, SQLite store, same contract as the stub.

usage: hub.py --socket PATH --db FILE (--tokens FILE | --test-mode)

Auth: header X-Agent-Token. --tokens names a JSON file {"TOKEN": {"agent": ID, "role": ROLE}};
an unknown token gets 401. In --test-mode without --tokens, the token itself is the agent
name (as in the stub), and the test routes /_test/advance and /_test/reset exist.
Clock (rule 5): in --test-mode with HUB_CLOCK_FILE set, time is that file (modules/hub/README.md);
otherwise real time. Stdlib only. Nothing here is installed or started by a unit (Phase 5).
"""
import argparse, http.server, json, os, re, socketserver, sys, threading, time
from urllib.parse import parse_qsl, urlsplit

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import routes as R  # noqa: E402
import store as S  # noqa: E402

CONTRACT = os.path.join(HERE, "contract", "hub-api.json")
PY = {"string": str, "integer": int, "boolean": bool, "object": dict, "array": list}


class Clock:
    """The only place that reads time. File clock (test mode) or real time + offset."""

    def __init__(self, path=None):
        self.path, self.offset = path, 0
        if path:
            self.now()  # a missing or bad file is an error at start, not a fallback

    def now(self):
        if self.path:
            with open(self.path) as f:
                return int(f.read().strip())
        return int(time.time()) + self.offset

    def advance(self, seconds):
        if self.path:
            tmp = self.path + ".tmp"
            with open(tmp, "w") as f:
                f.write("%d\n" % (self.now() + seconds))
            os.replace(tmp, self.path)
        else:
            self.offset += seconds


def check(schema, value):
    """Validate a request body against a contract type; unknown input is rejected loudly."""
    if not isinstance(value, dict):
        raise R.HubError("wrong_type")
    props = schema["properties"]
    for k in value:
        if k not in props:
            raise R.HubError("unknown_field", k)
    for k in schema["required"]:
        if k not in value:
            raise R.HubError("missing_field", k)
    for k, v in value.items():
        p = props[k]
        ok = isinstance(v, PY[p["type"]]) and not (p["type"] == "integer" and isinstance(v, bool))
        if not ok or ("enum" in p and v not in p["enum"]):
            raise R.HubError("wrong_type", k)


def handler_name(r):
    return "r_" + r["method"].lower() + "_" + re.sub(r"\W+", "_", r["path"]).strip("_")


class Hub:
    def __init__(self, contract, store, tokens, test_mode):
        self.c, self.tokens, self.test_mode = contract, tokens, test_mode
        self.routes = R.Routes(store, threading.Condition(store.lock), contract)
        self.table = []
        for r in contract["routes"]:
            rx = re.compile("^" + re.sub(r"\{(\w+)\}", r"(?P<\1>[^/]+)", r["path"]) + "$")
            if not hasattr(self.routes, handler_name(r)):
                raise SystemExit("hub: no handler for %s %s" % (r["method"], r["path"]))
            self.table.append((r, rx))

    def agent_of(self, token):
        if not token:
            raise R.HubError("unauthorized")
        if self.tokens is None:  # test mode without a token file: the name is also the role
            return token, token
        if token not in self.tokens:
            raise R.HubError("unauthorized")
        return self.tokens[token]["agent"], self.tokens[token].get("role")

    def epoch(self):
        with self.routes.cond:
            return self.routes.s.fence()[0]

    def check_epoch(self, headers):
        """v6 (#2134): a POST's X-Hub-Epoch. Missing = the hub's own. Call under the writer lock."""
        raw = headers.get(self.c["epoch_header"])
        if raw is None:
            return
        try:
            n = int(raw)
        except ValueError:
            raise R.HubError("wrong_type", self.c["epoch_header"])
        epoch, role, _ = self.routes.s.fence()
        if n > epoch and role != "fenced":
            self.routes.supersede(n)  # a newer hub exists: stop taking writes here
        if n != epoch:
            raise R.HubError("stale_epoch", self.c["epoch_header"], epoch)

    def handle(self, method, path, query, headers, raw):
        """Return (status, body). Never raises."""
        try:
            return self._handle(method, path, query, headers, raw)
        except R.HubError as e:
            body = {"error": e.code}
            if e.field:
                body["field"] = e.field
            if e.epoch is not None:
                body["epoch"] = e.epoch
            return self.c["error_codes"][e.code], body
        except S.FencedError:  # the store refused: this hub is not primary (#2134: 409, not 500)
            body = {"error": "stale_epoch", "field": self.c["epoch_header"], "epoch": self.epoch()}
            return self.c["error_codes"]["stale_epoch"], body
        except Exception as e:
            sys.stderr.write("hub: internal error: %r\n" % e)
            return 500, {"error": "internal"}

    def _handle(self, method, path, query, headers, raw):
        route, args = None, {}
        for r, rx in self.table:
            m = rx.match(path)
            if m and r["method"] == method and (self.test_mode or not r.get("test_only")):
                route, args = r, m.groupdict()
                break
        if not route:
            raise R.HubError("not_found")
        agent, role = "anonymous", None
        if "%s %s" % (method, route["path"]) not in self.c["public_routes"]:
            agent, role = self.agent_of(headers.get(self.c["auth_header"], ""))
        fence_route = route["path"].startswith("/fence/")
        if fence_route and role not in self.c["fence_roles"]:
            raise R.HubError("forbidden")
        qspec = route.get("query", {})
        for k in query:
            if k not in qspec:
                raise R.HubError("unknown_field", k)
        for k, need in qspec.items():
            if need == "required" and k not in query:
                raise R.HubError("missing_field", k)
        body = {}
        if route["request"]:
            try:
                body = json.loads(raw) if raw.strip() else {}
            except ValueError:
                raise R.HubError("bad_request")
            check(self.c["types"][route["request"]], body)
        fn = getattr(self.routes, handler_name(route))
        if route["path"] == "/events":
            return fn(agent, args, query, body)  # waits on the condition; must not hold the lock
        key = headers.get(self.c["idempotency_header"]) if method == "POST" else None
        with self.routes.cond:  # one writer at a time: idempotency check, expiry and write together
            if key:
                saved = self.routes.saved_answer(agent, key)
                if saved:
                    return saved
            if method == "POST" and not fence_route and not route.get("test_only"):
                self.check_epoch(headers)
            self.routes.last_expired = self.routes.expire()  # rule 4: lazy expiry on every call
            self.routes.idem_key = key
            try:
                return fn(agent, args, query, body)
            finally:
                self.routes.idem_key = None


def make_server(path, hub, mode=None):
    class H(http.server.BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, *a):
            pass

        def do(self):
            u = urlsplit(self.path)
            n = int(self.headers.get("Content-Length") or 0)
            raw = self.rfile.read(n).decode("utf-8", "replace") if n else ""
            status, body = hub.handle(self.command, u.path, dict(parse_qsl(u.query)), self.headers, raw)
            data = json.dumps(body).encode()
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.send_header(hub.c["epoch_header"], str(hub.epoch()))
            self.end_headers()
            self.wfile.write(data)

        do_GET = do_POST = do_PUT = do_DELETE = do

    class Srv(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
        daemon_threads = True
        request_queue_size = 128  # default 5: concurrent agents got EAGAIN

        def get_request(self):
            req, _ = super().get_request()
            return req, ("local", 0)

    if os.path.exists(path):
        os.unlink(path)
    old = os.umask(0o077)  # socket is owner-only: the token is not the only lock
    try:
        srv = Srv(path, H)
    finally:
        os.umask(old)
    if mode is not None:  # the unit opens it to the socket group (#1983)
        os.chmod(path, mode)
    return srv


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--socket", required=True)
    ap.add_argument("--db", required=True)
    ap.add_argument("--tokens")
    ap.add_argument("--test-mode", action="store_true")
    ap.add_argument("--socket-mode", type=lambda v: int(v, 8),
                    help="octal mode set on the socket after bind, e.g. 0660 (default 0600)")
    a = ap.parse_args()
    if not a.tokens and not a.test_mode:
        ap.error("--tokens FILE is required outside --test-mode")
    tokens = None
    if a.tokens:
        with open(a.tokens) as f:
            tokens = json.load(f)
    clock = Clock(os.environ.get("HUB_CLOCK_FILE") if a.test_mode else None)
    with open(CONTRACT) as f:
        contract = json.load(f)
    hub = Hub(contract, S.Store(a.db, clock), tokens, a.test_mode)
    make_server(a.socket, hub, a.socket_mode).serve_forever()


if __name__ == "__main__":
    main()
