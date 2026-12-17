"""client_errors.py: the web app's JS error log (#110).

The page sends {msg, src, line, col, stack, page, ua, time} from
window.onerror / unhandledrejection. This module checks and caps the
body, appends one JSON line to STATE/client-errors.jsonl (1 MB cap,
one .1 rotation), limits each client, and queues at most one
secretary alert per new error signature a day. No user input is
sent by the page, only the error. #959: a fetch that timed out or
failed is logged too (kind fetch-fail: url, start, ms, online, ping), no alert. Stdlib only.
"""
import hashlib, json, os, re, threading, time

LOG_MAX = 1_000_000      # bytes; then client-errors.jsonl -> .1
RATE_MAX, RATE_SECS = 10, 60   # per client address
ALERTS_PER_DAY = 5       # all signatures together
CAPS = {"msg": 300, "src": 300, "stack": 2048, "page": 200, "ua": 200}
_CTRL = re.compile(r"[\x00-\x08\x0b-\x1f\x7f]")


def clean(body):
    """Return the stored record, or None if the body is not valid."""
    if not isinstance(body, dict) or not isinstance(body.get("msg"), str) or not body["msg"].strip():
        return None
    rec = {}
    for k, cap in CAPS.items():
        v = body.get(k, "")
        if not isinstance(v, str):
            return None
        rec[k] = _CTRL.sub("?", v)[:cap]
    for k in ("line", "col"):
        v = body.get(k, 0)
        if isinstance(v, bool) or not isinstance(v, int):
            return None
        rec[k] = max(0, min(v, 10**7))
    if body.get("kind") == "fetch-fail":   # #959: a fetch that timed out or failed
        rec["kind"] = "fetch-fail"
        v = body.get("url", "")
        if not isinstance(v, str):
            return None
        rec["url"] = _CTRL.sub("?", v)[:100]
        for k in ("start", "ms", "online", "ping"):   # start: epoch ms; ping: 1 = an api/active ping got through
            v = body.get(k, 0)
            if isinstance(v, bool) or not isinstance(v, int):
                return None
            rec[k] = max(0, min(v, 10**14))
    return rec


class ClientErrors:
    def __init__(self, state_dir, queue, clock=time.time):
        self.log = os.path.join(state_dir, "client-errors.jsonl")
        self.seen = os.path.join(state_dir, "client-error-alerts.json")
        self.queue, self.clock = queue, clock   # queue(title, body) raises on failure
        self.hits = {}
        self.lock = threading.Lock()

    def record(self, client, body):
        """-> (HTTP code, dict). 400 bad body, 429 rate limit."""
        rec = clean(body)
        if rec is None:
            return 400, {"error": "bad error report"}
        now = self.clock()
        with self.lock:
            recent = [t for t in self.hits.get(client, []) if t > now - RATE_SECS]
            if len(recent) >= RATE_MAX:
                self.hits[client] = recent
                return 429, {"error": "too many error reports"}
            self.hits[client] = recent + [now]
            if len(self.hits) > 500:   # forget idle clients
                self.hits = {c: ts for c, ts in self.hits.items() if ts and ts[-1] > now - RATE_SECS}
            rec["time"] = int(now)
            rec["client"] = client
            self._append(rec)
            if rec.get("kind") != "fetch-fail":   # a network drop is no bug: log only
                self._alert(rec, now)
        return 200, {"ok": True}

    def _append(self, rec):
        try:
            if os.path.getsize(self.log) >= LOG_MAX:
                os.replace(self.log, self.log + ".1")
        except OSError:
            pass
        fd = os.open(self.log, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
        with os.fdopen(fd, "a", encoding="utf-8") as f:
            f.write(json.dumps(rec) + "\n")

    def _alert(self, rec, now):
        """One alert per signature (msg+src+line) a day, ALERTS_PER_DAY in all."""
        day = time.strftime("%Y-%m-%d", time.gmtime(now))
        sig = hashlib.sha1(f"{rec['msg']}|{rec['src']}|{rec['line']}".encode()).hexdigest()[:12]
        try:
            with open(self.seen, encoding="utf-8") as f:
                seen = json.load(f)
            if not isinstance(seen, dict):
                seen = {}
        except (OSError, ValueError):
            seen = {}
        seen = {k: v for k, v in seen.items() if v == day}   # drop old days
        if sig in seen or len(seen) >= ALERTS_PER_DAY:
            return
        title = "App JS error: " + rec["msg"][:100]
        body = (f"The comms app page hit a JS error (log: client-errors.jsonl, signature {sig}).\n"
                f"msg: {rec['msg']}\nat: {rec['src']}:{rec['line']}:{rec['col']}\n"
                f"page: {rec['page']}\nua: {rec['ua']}\nstack:\n{rec['stack']}\n")
        try:
            self.queue(title, body)
        except Exception:   # secretary down: log line stays, retry on the next error
            return
        seen[sig] = day
        tmp = self.seen + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(seen, f)
        os.replace(tmp, self.seen)
