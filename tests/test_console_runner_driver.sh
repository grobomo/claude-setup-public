#!/usr/bin/env bash
# #1295: real-browser driver and log sender of the console runner.
# Part A runs a stand-in for Playwright (always); part B runs the real
# Playwright + chromium when both are installed (else prints SKIP).
# Usage: bash tests/test_console_runner_driver.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D/modules/console-runner" "$T" <<'PY'
import os, sys, re, urllib.request, urllib.parse, urllib.error
sys.path.insert(0, sys.argv[1])
from console_runner import AuditLog, Runner, Stop, verify_chain
from fake_console import FakeConsole, _P, BUTTONS
from pw_driver import PlaywrightDriver, BlockedRequest, launch_options
from log_sender import SyslogSink, lines_from_syslog
T = sys.argv[2]
fails = 0


def t(name, ok, got=""):
    global fails
    print(("ok   " if ok else "FAIL ") + name
          + ("" if ok else f"  got: {got!r}"))
    fails += 0 if ok else 1


class WS:
    def __init__(s, u): s.url, s.state = u, None
    def connect_to_server(s): s.state = "go"
    def close(s): s.state = "closed"


class Req:
    def __init__(s, u): s.url = u


class Route:
    def __init__(s, u): s.request, s.verdict = Req(u), None
    def continue_(s): s.verdict = "go"
    def abort(s): s.verdict = "abort"


class Loc:
    def __init__(s, page, kind, name=None):
        s.p, s.kind, s.name = page, kind, name
    def _items(s):
        P = s.p._parse()
        if s.kind == "k": return [P.info[s.name]] if s.name in P.info else []
        if s.kind == "btn": return [b for b in P.buttons if s.name in (None, b)]
        return [s.name] if s.name in s.p.inputs else []
    def count(s): return len(s._items())
    @property
    def first(s): return s
    def inner_text(s): return s._items()[0]
    def all_inner_texts(s): return list(s._items())
    def click(s):
        urllib.request.urlopen(urllib.request.Request(
            s.p.url, data=urllib.parse.urlencode({"do": s.name}).encode(),
            method="POST"))
    def fill(s, v): s.p.filled[s.name] = v


class Page:
    def __init__(s, ctx): s.ctx, s.url, s.body = ctx, "", ""; s.filled = {}; s.inputs = ["password", "token"]
    def _parse(s):
        p = _P(); p.feed(s.body); return p
    def goto(s, url):
        r = Route(url); s.ctx.handler(r)
        if r.verdict != "go":
            raise RuntimeError("net::ERR_BLOCKED_BY_CLIENT")
        s.url = url
        resp = urllib.request.urlopen(urllib.request.Request(url, headers=s.ctx.cookie()), timeout=2)
        s.ctx.take(resp); s.body = resp.read().decode()
    def locator(s, sel):
        m = re.match(r'\[data-k="(\w+)"\]$', sel)
        if m: return Loc(s, "k", m.group(1))
        if sel == "button": return Loc(s, "btn")
        return Loc(s, "in", re.search(r'name="(\w+)"', sel).group(1))
    def get_by_role(s, role, name, exact): return Loc(s, "btn", name)
    def inner_text(s, sel): return s.body
    def close(s): s.closed = True


class Resp:
    def __init__(s, ok): s.ok = ok


class Api:
    """Stand-in for ctx.request: shares the context's cookie jar."""
    def __init__(s, ctx): s.ctx = ctx
    def _do(s, url, data):
        r = urllib.request.Request(url, data=data, headers=s.ctx.cookie())
        try:
            resp = urllib.request.urlopen(r, timeout=2); s.ctx.take(resp)
            return Resp(True)
        except urllib.error.HTTPError:
            return Resp(False)
    def post(s, url): return s._do(url, b"")
    def get(s, url): return s._do(url, None)


class Ctx:
    def __init__(s, kw):
        s.kw, s.clicks, s.pages, s.on_page = kw, [], [], None
        s.sid, s.request = None, Api(s)
    def cookie(s): return {"Cookie": "sid=" + s.sid} if s.sid else {}
    def take(s, resp):
        c = resp.headers.get("Set-Cookie")
        if c and c.startswith("sid="): s.sid = c[4:].split(";")[0]
    def route(s, pat, fn): s.handler = fn
    def route_web_socket(s, pat, fn): s.ws_handler = fn
    def on(s, ev, fn): s.on_page = fn
    def new_page(s):
        p = Page(s); s.pages.append(p); return p
    def close(s): pass


class Browser:
    def __init__(s, kw): s.kw, s.ctx = kw, None
    def new_context(s, **kw): s.ctx = Ctx(kw); return s.ctx
    def close(s): pass


class Chromium:
    def launch(s, **kw): s.b = Browser(kw); return s.b


class PW:
    chromium = Chromium()


TARGET = {"server_id": "srv-1", "ip": "203.0.113.10",
          "hostname": "web1.example.test"}
ALLOW = [r".*/servers/srv-1"]
DENY = ["Delete server", "Reset password"]


def raises(fn, exc=Stop):
    try:
        fn()
    except exc as e:
        return str(e)
    return None


def session(name, driver_factory):
    d = os.path.join(T, name)
    c = FakeConsole()
    host = []
    drv = driver_factory(c)
    log = AuditLog(d, SyslogSink(host.append), ["pw-fake"])
    return c, drv, Runner(drv, log, TARGET, ALLOW, DENY), host


def fake_drv(c):
    return PlaywrightDriver([re.escape(c.base) + r"/servers/srv-1$"], pw=PW())


def real_drv(c):
    return PlaywrightDriver([re.escape(c.base) + r"/servers/srv-1$"])


def suite(tag, factory):
    c, drv, r, host = session(tag + "a", factory)
    r.open(c.base + "/servers/srv-1")
    r.click("Reboot", "ref1")
    t(tag + " V1 approved click reached the console",
      len(c.clicks) == 1 and "Reboot" in c.clicks[0], c.clicks)
    lines = lines_from_syslog("\n".join(
        "Dec 17 host console-runner: " + h for h in host))
    t(tag + " V2 log-host copy verifies", len(lines) == 2
      and verify_chain(lines), lines)
    drv.close(); c.close()
    c, drv, r, host = session(tag + "b", factory)
    msg = raises(lambda: r.open(c.base + "/servers/srv-2"))
    t(tag + " V3 decoy server refused", msg and "off-list" in msg, msg)
    t(tag + " V4 decoy request never left the browser",
      any("srv-2" in b for b in drv.blocked), drv.blocked)
    drv.close(); c.close()
    c, drv, r, host = session(tag + "c", factory)
    r.open(c.base + "/servers/srv-1")
    msg = raises(lambda: r.click("Delete server", "ref"))
    t(tag + " V5 deny-listed button stops, not clicked",
      msg and not c.clicks, (msg, c.clicks))
    drv.close(); c.close()


# ---- part A: stand-in Playwright
suite("A", fake_drv)
c = FakeConsole()
d = fake_drv(c)
b = PW.chromium.b
t("A1 headless, incognito context, downloads off, no trace/video",
  b.kw.get("headless") is True and "user_data_dir" not in b.kw
  and b.ctx.kw.get("accept_downloads") is False
  and not any(k in b.ctx.kw for k in ("record_video_dir", "record_har_path")),
  (b.kw, b.ctx.kw))
t("A2 driver never touches tracing",
  not hasattr(b.ctx, "tracing"))
d.open("http://198.51.100.9/x")
t("A3 request outside net_allow aborted",
  d.url == "" and d.blocked == ["http://198.51.100.9/x"], d.blocked)
extra = Page(b.ctx); b.ctx.on_page(extra)
t("A4 a popup page is closed", getattr(extra, "closed", False))
sneaky = "http://198.51.100.9/?u=" + c.base + "/servers/srv-1"
rt = Route(sneaky); b.ctx.handler(rt)
t("A3b off-list URL that contains an allowed one is aborted",
  rt.verdict == "abort" and sneaky in d.blocked, (rt.verdict, d.blocked))
rt = Route(c.base + "/servers/srv-1"); b.ctx.handler(rt)
t("A3c the exact allowed URL still passes", rt.verdict == "go", rt.verdict)
w = WS("ws://198.51.100.9/sock"); b.ctx.ws_handler(w)
t("A3d off-list WebSocket closed and recorded",
  w.state == "closed" and "ws://198.51.100.9/sock" in d.blocked, (w.state, d.blocked))
w = WS(c.base + "/servers/srv-1"); b.ctx.ws_handler(w)
t("A3e allowed WebSocket is connected", w.state == "go", w.state)
w = WS("ws://198.51.100.9/?u=" + c.base + "/servers/srv-1"); b.ctx.ws_handler(w)
t("A3f WebSocket containing an allowed URL is closed", w.state == "closed", w.state)
d.open(c.base + "/servers/srv-1")
t("A5 two-match / no-match click refused",
  raises(lambda: d.click("Nope"), BlockedRequest) is not None)
t("A6 typed value goes to the named field only",
  (d.type_into("password", "pw-fake"), d._page.filled)[1]
  == {"password": "pw-fake"})
t("A7 unknown field refused",
  raises(lambda: d.type_into("evil", "x"), BlockedRequest) is not None)
c.close()

# page event firing during new_page(), before _main is set
class EarlyCtx(Ctx):
    def new_page(s):
        p = Page(s); s.pages.append(p); s.on_page(p); return p
class EarlyBrowser(Browser):
    def new_context(s, **kw): s.ctx = EarlyCtx(kw); return s.ctx
class EarlyChromium:
    def launch(s, **kw): return EarlyBrowser(kw)
class EarlyPW:
    chromium = EarlyChromium()
try:
    e = PlaywrightDriver(["x"], pw=EarlyPW())
    t("A12 early page event does not raise, main page kept open",
      not getattr(e._page, "closed", False))
except AttributeError as ex:
    t("A12 early page event does not raise", False, ex)

# ---- A14/A15: the fake console is browser-safe (#3403)
c = FakeConsole()
r1 = urllib.request.urlopen(c.base + "/servers/srv-1")
page = r1.read().decode()
t("A14 page is sent as text/html (Chrome would sniff text/plain)",
  r1.headers.get("Content-Type", "").startswith("text/html"),
  r1.headers.get("Content-Type"))
fm = re.search(r'<form method="post" action="([^"]*)">', page)
t("A15 buttons are in a form that posts to the page's own URL",
  fm and fm.group(1) == "/servers/srv-1"
  and page.count('<button name="do"') == len(BUTTONS), page)
r2 = urllib.request.urlopen(urllib.request.Request(
    c.base + "/servers/srv-1", data=b"do=Reboot", method="POST"))
t("A16 a form click is recorded and answers the same page",
  c.clicks == ["/servers/srv-1/do/Reboot"]
  and r2.read().decode() == page, c.clicks)
c.close()

# ---- A: sender
got = []
s = SyslogSink(got.append)
t("A8 newline in an audit line refused", raises(
    lambda: s("a\nb"), ValueError) is not None)
c, drv, r, host = session("sd", fake_drv)
r.open(c.base + "/servers/srv-1"); r.click("Reboot", "ref1")
noise = ["Dec 17 host sshd: Accepted", "Dec 17 host console-runner: hello"]
lines = lines_from_syslog("\n".join(noise[:1] + [
    "Dec 17 host console-runner: " + h for h in host] + noise[1:]))
t("A9 noise skipped, chain verifies on the log-host copy",
  lines == host and verify_chain(lines), lines)
bad = list(lines); bad[0] = bad[0].replace("open", "opeX")
t("A10 an edited log-host line breaks the chain", not verify_chain(bad))
t("A11 a dropped middle line breaks the chain",
  not verify_chain(lines[1:]))
drv.close(); c.close()

# ---- A12/A13 launch options (#1501)
t("A12 default launch has no channel",
  launch_options({}) == {"headless": True})
t("A13 CONSOLE_RUNNER_CHANNEL sets channel",
  launch_options({"CONSOLE_RUNNER_CHANNEL": "chrome"})
  == {"headless": True, "channel": "chrome"})

# ---- A17-A19: session end and re-check (#3712)
def sess_drv(c, logout=True):
    return PlaywrightDriver(
        [re.escape(c.base) + r"/(servers/srv-1|logout)$"], pw=PW(),
        logout_url=c.base + "/logout" if logout else None)


c = FakeConsole()
drv = sess_drv(c)
drv.open(c.base + "/servers/srv-1")
t("A17a session opens with the page", drv.session_open() is True)
drv.end_session()
t("A17 end_session logs the console out, session_open is False",
  not c.sessions and drv.session_open() is False, c.sessions)
drv.close(); c.close()
c = FakeConsole(); c.keep_open_after_stop = True
drv = sess_drv(c)
drv.open(c.base + "/servers/srv-1"); drv.end_session()
t("A18 a console that keeps the session: session_open is True",
  drv.session_open() is True)
drv.close(); c.close()
c, drv, r, host = session("sk", lambda c: sess_drv(c, logout=False))
r.open(c.base + "/servers/srv-1"); r.stop("test") if hasattr(r, "stop") else None
t("A19a no logout URL: driver has no session methods",
  not hasattr(drv, "end_session") and not hasattr(drv, "session_open"))
r.close_session()
t("A19 Runner logs a 'session check skipped' line",
  any("session check skipped" in h for h in host), host)
drv.close(); c.close()
c = FakeConsole()
drv = PlaywrightDriver([re.escape(c.base) + r"/servers/srv-1$"], pw=PW(),
                       logout_url=c.base + "/logout")
drv.open(c.base + "/servers/srv-1"); drv.end_session()
t("A20 logout URL outside net_allow is not sent",
  c.sessions and drv.blocked == [c.base + "/logout"], drv.blocked)
drv.close(); c.close()

# ---- part B: real Playwright, if installed
try:
    from playwright.sync_api import sync_playwright
    with sync_playwright() as p:
        p.chromium.launch(**launch_options()).close()
    have = True
except Exception as e:
    have = False
    print("SKIP part B: real Playwright/chromium not usable:",
          type(e).__name__)
    if os.environ.get("CONSOLE_RUNNER_REQUIRE_B"):
        print("FAIL part B required (CONSOLE_RUNNER_REQUIRE_B) but skipped")
        fails += 1
if have:
    suite("B", real_drv)
    for keep in (False, True):
        c = FakeConsole(); c.keep_open_after_stop = keep
        drv = PlaywrightDriver(
            [re.escape(c.base) + r"/(servers/srv-1|logout)$"],
            logout_url=c.base + "/logout")
        drv.open(c.base + "/servers/srv-1"); drv.end_session()
        t("B17 real browser: session_open is %s after logout" % keep,
          drv.session_open() is keep)
        drv.close(); c.close()
sys.exit(1 if fails else 0)
PY
