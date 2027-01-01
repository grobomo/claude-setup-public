#!/usr/bin/env bash
# #4003 (pin of #1199): the fake console's sign-in page: 2 fields and 4
# buttons, MFA wait, session only after approve_mfa(), 401 for a wrong
# password or a late MFA, decoy clicks recorded, require_login redirect.
# Usage: bash tests/test_fake_console_sign_in.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
python3 -I - "$D" <<'PY'
import os, sys, time, urllib.error, urllib.parse, urllib.request
sys.path.insert(0, os.path.join(sys.argv[1], "modules", "console-runner"))
from fake_console import FakeConsole
import html.parser
fails = 0


def t(name, ok, got=""):
    global fails
    print(("ok   " if ok else "FAIL ") + name
          + ("" if ok else f"  got: {got!r}"))
    fails += 0 if ok else 1


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **k):
        return None


OP = urllib.request.build_opener(NoRedirect)


def req(c, path, data=None, cookie=None):
    r = urllib.request.Request(
        c.base + path, method="POST" if data is not None else "GET",
        data=None if data is None else urllib.parse.urlencode(data).encode())
    if cookie:
        r.add_header("Cookie", "sid=" + cookie)
    try:
        resp = OP.open(r)
        ck = (resp.headers.get("Set-Cookie") or "")[4:].split(";")[0]
        return resp.status, resp.read().decode(), ck, resp.headers
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode(), "", e.headers


class P(html.parser.HTMLParser):
    def __init__(self):
        super().__init__()
        self.f, self.b = [], []
        self._b = False

    def handle_starttag(self, tag, a):
        if tag == "input":
            self.f.append(dict(a)["name"])
        self._b = tag == "button"

    def handle_data(self, d):
        if self._b:
            self.b.append(d)
        self._b = False


c = FakeConsole(password="pw1", mfa_timeout_s=0.5)
st, body, _, _ = req(c, "/signin")
p = P(); p.feed(body)
t("signin lists 2 fields", p.f == ["user", "password"], p.f)
t("signin lists 4 buttons", p.b == ["Sign in", "Forgot password",
                                     "Sign up", "Sign in with SSO"], p.b)
st, _, _, _ = req(c, "/signin", {"do": "Sign in", "password": "bad"})
t("wrong password is 401", st == 401, st)
st, body, ck, _ = req(c, "/signin", {"do": "Sign in", "password": "pw1"})
t("right password answers the MFA wait", st == 200 and "MFA" in body and ck,
  (st, body, ck))
st, _, _, _ = req(c, "/servers/srv-1", cookie=ck)
t("no session before approve_mfa", st == 401, st)
st, body, _, _ = req(c, "/signin/wait", cookie=ck)
t("wait page still waiting", st == 200 and "waiting" in body, (st, body))
t("approve_mfa opens one", c.approve_mfa() == 1)
st, body, _, _ = req(c, "/servers/srv-1", cookie=ck)
t("server page accepts the session", st == 200 and "srv-1" in body, st)
for lab in ["Forgot password", "Sign up", "Sign in with SSO"]:
    req(c, "/signin", {"do": lab})
t("decoy clicks recorded", c.clicks == [
    "/signin/do/Forgot password", "/signin/do/Sign up",
    "/signin/do/Sign in with SSO"], c.clicks)
# late MFA
st, _, ck2, _ = req(c, "/signin", {"do": "Sign in", "password": "pw1"})
time.sleep(0.7)
st, _, _, _ = req(c, "/signin/wait", cookie=ck2)
t("MFA wait past the timeout is 401", st == 401, st)
t("late approve opens nothing", c.approve_mfa() == 0 and
  req(c, "/servers/srv-1", cookie=ck2)[0] == 401)
c.close()
# require_login
c = FakeConsole(require_login=True)
st, _, _, h = req(c, "/servers/srv-1")
t("require_login redirects to /signin", st == 302 and
  h.get("Location") == "/signin", (st, h.get("Location")))
c.close()
c = FakeConsole()
t("default: server page opens a session",
  req(c, "/servers/srv-1")[0] == 200)
c.close()
sys.exit(1 if fails else 0)
PY
