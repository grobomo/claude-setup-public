#!/usr/bin/python3 -I
"""Drive the #187 browser container over the DevTools protocol.

Every action is logged (JSON lines) to LOG; text typed into a
password field is logged as "***". URLs on the deny list
(checkout, payment, account settings) and buttons that buy,
pay or delete are always refused: Claude fills the cart and
stops; the user presses the final button in the login view
(decision 0045). There is no override.

Usage: control-browser.py ACTION [ARGS]
  open URL | text | shot FILE | click CSS | type CSS TEXT
  live DIR  (runs until stopped: newest frame -> DIR/live.jpg)
Env: CDP (default http://127.0.0.1:9222), BROWSER_LOG.
Exit 0 ok, 3 refused (deny list), 2 error.
Plan: wiki/plans/online-browsing.md
"""
import base64, collections, datetime, itertools, json, os, re, sys
import time
import urllib.parse, urllib.request

CDP = os.environ.get("CDP", "http://127.0.0.1:9222")
LOG = os.environ.get("BROWSER_LOG") or os.path.expanduser(
    "~/.local/state/claude-setup/browser/actions.log")
DENY = re.compile(r"checkout|/cart/(buy|pay)|payment|billing|"
                  r"/account/(settings|security)|/buy[/?]|"
                  r"place[-_]?order|purchase", re.I)


# Button text that spends money or changes the account:
DENY_TEXT = re.compile(
    r"\b(buy|pay|purchase|order|checkout|subscribe|"
    r"confirm\s+(order|payment|purchase)|delete\s+account)\b",
    re.I)


def denied(url):
    return bool(DENY.search(url or ""))


def log(entry, path=None):
    path = path or LOG
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    entry = dict(time=datetime.datetime.now(datetime.timezone.utc).isoformat(
        timespec="seconds"), **entry)
    with open(path, "a", encoding="utf-8") as f:
        f.write(json.dumps(entry) + "\n")


class Page:
    """One DevTools websocket to the first page target."""

    def __init__(self, cdp=CDP):
        from websockets.sync.client import connect
        with urllib.request.urlopen(cdp + "/json/list",
                                    timeout=10) as r:
            pages = [t for t in json.load(r) if t["type"] == "page"]
        if not pages:
            raise RuntimeError("no page target")
        self.cdp, self.target = cdp, pages[0]
        self._connect()

    def _connect(self):
        from websockets.sync.client import connect
        self.ws = connect(self.target["webSocketDebuggerUrl"],
                          max_size=50 * 2**20, open_timeout=10)
        self.ids = itertools.count(1)
        self.q = collections.deque()  # events seen during call()

    def reopen(self):
        """Replace this tab by a fresh one at the same URL.

        Chromium's startup tab cannot screencast ("Not attached
        to an active page"); a tab made by /json/new can.
        """
        url = self.url()
        req = urllib.request.Request(
            self.cdp + "/json/new?" + urllib.parse.quote(url, safe=""),
            method="PUT")
        with urllib.request.urlopen(req, timeout=10) as r:
            new = json.load(r)
        self.ws.close()
        urllib.request.urlopen(
            self.cdp + "/json/close/" + self.target["id"],
            timeout=10).close()
        self.target = new
        self._connect()

    def event(self, name, timeout=1):
        """Next event `name`, or None after `timeout` seconds."""
        end = time.monotonic() + timeout
        while True:
            while self.q:
                m = self.q.popleft()
                if m.get("method") == name:
                    return m
            left = end - time.monotonic()
            if left <= 0:
                return None
            try:
                m = json.loads(self.ws.recv(timeout=left))
            except TimeoutError:
                return None
            if m.get("method") == name:
                return m

    def call(self, method, **params):
        i = next(self.ids)
        self.ws.send(json.dumps({"id": i, "method": method,
                                 "params": params}))
        while True:
            m = json.loads(self.ws.recv(timeout=60))
            if m.get("id") == i:
                if "error" in m:
                    raise RuntimeError(f"{method}: {m['error']}")
                return m.get("result", {})
            if "method" in m:
                self.q.append(m)
                if len(self.q) > 100:  # nobody reads them
                    self.q.popleft()

    def js(self, expr):
        r = self.call("Runtime.evaluate", expression=expr,
                      returnByValue=True, awaitPromise=True)
        if "exceptionDetails" in r:
            raise RuntimeError("js: " + str(
                r["exceptionDetails"].get("text")))
        return r["result"].get("value")

    def url(self):
        return self.js("location.href")


def write_atomic(path, data):
    """Write via a temp file + rename: readers never see half."""
    tmp = path + ".tmp"
    with open(tmp, "wb") as f:
        f.write(data)
    os.replace(tmp, path)


BEAT = 5  # s; the viewer's stale limit is 15


def live(page, outdir, seconds=None, now=time.monotonic):
    """#187: write each screencast frame to outdir/live.jpg.

    Also outdir/live.json (time, URL, frame size). View only: deny-listed
    URLs are shown too, watching is not acting. Chromium sends
    a frame only when the page changes; each one is acked, or
    it stops sending. An idle page sends none, so live.jpg's
    time is refreshed every BEAT s: the viewer shows "Browser
    off" only when this loop stops. Runs until `seconds` pass
    (None: until stopped). Returns the number of frames.
    """
    os.makedirs(outdir, exist_ok=True)
    opts = dict(format="jpeg", quality=50, maxWidth=480,
                maxHeight=960)
    try:
        page.call("Page.startScreencast", **opts)
    except RuntimeError as e:
        if "Not attached" not in str(e):
            raise
        page.reopen()
        page.call("Page.startScreencast", **opts)
    n, beat = 0, now()
    end = None if seconds is None else beat + seconds
    jpg = os.path.join(outdir, "live.jpg")
    try:
        while True:
            t = now()
            if end is not None and t >= end:
                break
            m = page.event("Page.screencastFrame", timeout=1)
            if m is None:
                if t - beat >= BEAT and os.path.exists(jpg):
                    os.utime(jpg)
                    beat = t
                continue
            beat = t
            p = m["params"]
            write_atomic(jpg, base64.b64decode(p["data"]))
            meta = {"time": datetime.datetime.now(
                        datetime.timezone.utc).isoformat(
                        timespec="seconds"), "url": page.url()}
            md = p.get("metadata") or {}
            # Frame size in CSS px: input-browser.py maps taps
            # with it (#187 login view).
            for k in ("deviceWidth", "deviceHeight", "offsetTop",
                      "pageScaleFactor"):
                if isinstance(md.get(k), (int, float)):
                    meta[k] = md[k]
            write_atomic(os.path.join(outdir, "live.json"),
                         json.dumps(meta).encode())
            page.call("Page.screencastFrameAck",
                      sessionId=p["sessionId"])
            n += 1
    finally:
        try:
            page.call("Page.stopScreencast")
        except (RuntimeError, OSError):
            pass
    return n


STOP = ("Claude stops here; the user presses it in the"
        " login view (decision 0045)")


def act(page, action, args, logf=None):
    """Run one action; returns (exit code, output text)."""
    entry = {"action": action}
    if action == "open":
        target = args[0]
    else:
        target = page.url()
    entry["url"] = target
    if denied(target):
        log(dict(entry, result="refused", why=STOP), logf)
        return 3, f"refused: {target} is on the deny list; {STOP}"
    out = ""
    if action == "open":
        page.call("Page.navigate", url=target)
        page.js("new Promise(r => document.readyState=='complete'"
                " ? r() : addEventListener('load', () => r()))")
    elif action == "text":
        out = page.js("document.body.innerText")
    elif action == "shot":
        data = page.call("Page.captureScreenshot")["data"]
        with open(args[0], "wb") as f:
            f.write(base64.b64decode(data))
        out = args[0]
    elif action in ("click", "type"):
        sel = json.dumps(args[0])
        kind = page.js(f"(e => e ? e.type || e.tagName : null)"
                       f"(document.querySelector({sel}))")
        if kind is None:
            log(dict(entry, css=args[0], result="no element"), logf)
            return 2, f"no element: {args[0]}"
        entry["css"] = args[0]
        if action == "click":
            label = page.js(
                f"(e => (e.innerText || e.value || '') + ' ' +"
                f" (e.getAttribute('aria-label') || ''))"
                f"(document.querySelector({sel}))") or ""
            entry["label"] = label.strip()[:80]
            if DENY_TEXT.search(label) and not denied(target):
                log(dict(entry, result="refused", why=STOP), logf)
                return 3, f"refused: button '{label.strip()}'; {STOP}"
            page.js(f"document.querySelector({sel}).click()")
        else:
            page.js(f"document.querySelector({sel}).focus()")
            page.call("Input.insertText", text=args[1])
            entry["text"] = ("***" if str(kind).lower() == "password"
                             else args[1])
    log(dict(entry, result="ok"), logf)
    return 0, out


ARITY = {"open": 1, "text": 0, "shot": 1, "click": 1, "type": 2,
         "live": 1}


def main(argv, page_fn=Page):
    args = list(argv)
    if not args or ARITY.get(args[0]) != len(args) - 1:
        print(next(x for x in __doc__.splitlines()
                   if x.startswith("Usage")), file=sys.stderr)
        return 2
    try:
        if args[0] == "live":
            log({"action": "live", "dir": args[1],
                 "result": "started"})
            for _ in range(30):  # Chromium may still be starting
                try:
                    page = page_fn()
                    break
                except OSError:
                    time.sleep(1)
            else:
                page = page_fn()
            n = live(page, args[1])
            rc, out = 0, f"{n} frames"
        else:
            rc, out = act(page_fn(), args[0], args[1:])
    except (RuntimeError, OSError, ValueError, TimeoutError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    print(out, file=sys.stderr if rc else sys.stdout)
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
