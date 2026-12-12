#!/usr/bin/python3 -I
"""Drive the #187 browser container over the DevTools protocol.

Every action is logged (JSON lines) to LOG; text typed into a
password field is logged as "***". URLs on the deny list
(checkout, payment, account settings) are refused unless
--approved REF is given and checks out (see check_approval):
REF is the URL of the user's "yes" comment on GitHub.

Usage: control-browser.py ACTION [ARGS] [--approved REF]
  open URL | text | shot FILE | click CSS | type CSS TEXT
Env: CDP (default http://127.0.0.1:9222), BROWSER_LOG.
Exit 0 ok, 3 refused (deny list), 2 error.
Plan: wiki/plans/online-browsing.md
"""
import base64, datetime, itertools, json, os, re, subprocess, sys
import urllib.request

CDP = os.environ.get("CDP", "http://127.0.0.1:9222")
LOG = os.environ.get("BROWSER_LOG") or os.path.expanduser(
    "~/.local/state/claude-setup/browser/actions.log")
DENY = re.compile(r"checkout|/cart/(buy|pay)|payment|billing|"
                  r"/account/(settings|security)|/buy[/?]|"
                  r"place[-_]?order|purchase", re.I)


USED = os.path.expanduser(
    "~/.local/state/claude-setup/browser/approvals-used")
REF = re.compile(r"https://github\.com/([\w.-]+)/([\w.-]+)/"
                 r"issues/(\d+)#issuecomment-(\d+)")


def gh(path, paginate=False):
    """JSON from the GitHub API through gh (list when paginate)."""
    cmd = ["gh", "api", path]
    if paginate:
        cmd += ["--paginate", "--jq", ".[]"]
    r = subprocess.run(cmd, capture_output=True, text=True,
                       timeout=60)
    if r.returncode != 0:
        raise RuntimeError("gh api: " + r.stderr.strip()[-200:])
    if paginate:
        return [json.loads(x) for x in r.stdout.splitlines() if x]
    return json.loads(r.stdout)


def check_approval(ref, target, api=gh, used=None):
    """'' if REF approves TARGET, else the reason it does not.

    REF must be a comment on a GitHub issue that
    - was written by the repo owner (the user, not Claude),
    - starts with "yes",
    - follows an ask (the last comment before it by anyone
      else) that contains TARGET exactly,
    - has not been used before (one yes, one action).
    """
    used = used or USED
    m = REF.fullmatch(ref or "")
    if not m:
        return "REF must be an issue comment URL"
    owner, name, num, cid = m.groups()
    try:
        done = open(used).read().split()
    except OSError:
        done = []
    if cid in done:
        return "this yes was already used"
    yes = api(f"repos/{owner}/{name}/issues/comments/{cid}")
    if not yes.get("issue_url", "").endswith(f"/issues/{num}"):
        return "comment is not on that issue"
    if yes.get("user", {}).get("login") != owner:
        return "comment is not by the repo owner"
    if not re.match(r"\s*yes\b", yes.get("body", ""), re.I):
        return "comment does not start with yes"
    before = [c for c in api(
        f"repos/{owner}/{name}/issues/{num}/comments", True)
        if c["id"] < int(cid)
        and c.get("user", {}).get("login") != owner]
    if not before or target not in before[-1].get("body", ""):
        return "the ask before the yes does not name this URL"
    os.makedirs(os.path.dirname(used), mode=0o700, exist_ok=True)
    with open(used, "a") as f:
        f.write(cid + "\n")
    return ""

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
        self.ws = connect(pages[0]["webSocketDebuggerUrl"],
                          max_size=50 * 2**20, open_timeout=10)
        self.ids = itertools.count(1)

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

    def js(self, expr):
        r = self.call("Runtime.evaluate", expression=expr,
                      returnByValue=True, awaitPromise=True)
        if "exceptionDetails" in r:
            raise RuntimeError("js: " + str(
                r["exceptionDetails"].get("text")))
        return r["result"].get("value")

    def url(self):
        return self.js("location.href")


def refuse_until_decided(ref, target):
    """Interim (#187): no yes counts until the user picks a|b|c."""
    return "approval method not decided yet (#187)"


def act(page, action, args, approved=None, logf=None,
        verify=refuse_until_decided):
    """Run one action; returns (exit code, output text)."""
    entry = {"action": action, "approved": approved}
    if action == "open":
        target = args[0]
    else:
        target = page.url()
    entry["url"] = target
    if denied(target):
        why = verify(approved, target) if approved else \
            "needs --approved REF (a per-item yes)"
        if why:
            log(dict(entry, result="refused", why=why), logf)
            return 3, f"refused: {target} is on the deny list; {why}"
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
                why = verify(approved, target) \
                    if approved else "button needs --approved REF"
                if why:
                    log(dict(entry, result="refused", why=why), logf)
                    return 3, f"refused: button '{label.strip()}'; {why}"
            page.js(f"document.querySelector({sel}).click()")
        else:
            page.js(f"document.querySelector({sel}).focus()")
            page.call("Input.insertText", text=args[1])
            entry["text"] = ("***" if str(kind).lower() == "password"
                             else args[1])
    log(dict(entry, result="ok"), logf)
    return 0, out


ARITY = {"open": 1, "text": 0, "shot": 1, "click": 1, "type": 2}


def main(argv, page_fn=Page):
    args = list(argv)
    approved = None
    if "--approved" in args:
        i = args.index("--approved")
        if i + 1 >= len(args):
            args = []
        else:
            approved = args[i + 1]
            del args[i:i + 2]
    if not args or ARITY.get(args[0]) != len(args) - 1:
        print(next(x for x in __doc__.splitlines()
                   if x.startswith("Usage")), file=sys.stderr)
        return 2
    try:
        rc, out = act(page_fn(), args[0], args[1:], approved)
    except (RuntimeError, OSError, ValueError, TimeoutError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    print(out, file=sys.stderr if rc else sys.stdout)
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
