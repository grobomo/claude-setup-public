#!/usr/bin/env bash
# #1295: real-browser driver and log sender of the console runner.
# Part A runs a stand-in for Playwright (always); part B runs the real
# Playwright + chromium when both are installed (else prints SKIP).
# Usage: bash tests/test_console_runner_driver.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D/modules/console-runner" "$T" <<'PY'
import os, sys, re, urllib.request, urllib.parse
sys.path.insert(0, sys.argv[1])
from console_runner import AuditLog, Runner, Stop, verify_chain
from fake_console import FakeConsole, _P
from pw_driver import PlaywrightDriver, BlockedRequest
from log_sender import SyslogSink, lines_from_syslog
T = sys.argv[2]
fails = 0


def t(name, ok, got=""):
    global fails
    print(("ok   " if ok else "FAIL ") + name
          + ("" if ok else f"  got: {got!r}"))
    fails += 0 if ok else 1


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
            s.p.url.rstrip("/") + "/do/" + urllib.parse.quote(s.name),
            data=b"", method="POST"))
    def fill(s, v): s.p.filled[s.name] = v


class Page:
    def __init__(s, ctx): s.ctx, s.url, s.body = ctx, "", ""; s.filled = {}; s.inputs = ["password", "token"]
    def _parse(s):
        p = _P(); p.feed(s.body); return p
    def goto(s, url):
        r = Route(url); s.ctx.handler(r)
        if r.verdict != "go":
            raise RuntimeError("net::ERR_BLOCKED_BY_CLIENT")
        s.url = url; s.body = urllib.request.urlopen(url, timeout=2).read().decode()
    def locator(s, sel):
        m = re.match(r'\[data-k="(\w+)"\]$', sel)
        if m: return Loc(s, "k", m.group(1))
        if sel == "button": return Loc(s, "btn")
        return Loc(s, "in", re.search(r'name="(\w+)"', sel).group(1))
    def get_by_role(s, role, name, exact): return Loc(s, "btn", name)
    def inner_text(s, sel): return s.body
    def close(s): s.closed = True


class Ctx:
    def __init__(s, kw): s.kw, s.clicks, s.pages, s.on_page = kw, [], [], None
    def route(s, pat, fn): s.handler = fn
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
ALLOW = [r"/servers/srv-1$"]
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
d.open(c.base + "/servers/srv-1")
t("A5 two-match / no-match click refused",
  raises(lambda: d.click("Nope"), BlockedRequest) is not None)
t("A6 typed value goes to the named field only",
  (d.type_into("password", "pw-fake"), d._page.filled)[1]
  == {"password": "pw-fake"})
t("A7 unknown field refused",
  raises(lambda: d.type_into("evil", "x"), BlockedRequest) is not None)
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

# ---- part B: real Playwright, if installed
try:
    from playwright.sync_api import sync_playwright
    with sync_playwright() as p:
        p.chromium.launch(headless=True).close()
    have = True
except Exception as e:
    have = False
    print("SKIP part B: real Playwright/chromium not usable:",
          type(e).__name__)
if have:
    suite("B", real_drv)
sys.exit(1 if fails else 0)
PY
