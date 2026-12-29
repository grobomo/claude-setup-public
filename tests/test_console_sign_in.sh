#!/usr/bin/env bash
# #4040 (pin of #1199): modules/console-runner/sign_in.py on the fake
# console: types the credential, clicks only the sign-in label, waits for
# MFA; every wrong case stops; the password is in no log line or shot.
# Usage: bash tests/test_console_sign_in.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D/modules/console-runner" "$T" <<'PY'
import os, re, sys, threading, time, urllib.error, urllib.parse
sys.path.insert(0, sys.argv[1])
from console_runner import AuditLog, Credential, Runner, Stop, verify_chain
from fake_console import FakeConsole, FakeDriver
from sign_in import sign_in
T = sys.argv[2]
fails = 0
PW = "Fake-Sign1n-pw-77"
TARGET = {"server_id": "srv-1", "ip": "203.0.113.10",
          "hostname": "web1.example.test"}


def t(name, ok, got=""):
    global fails
    print(("ok   " if ok else "FAIL ") + name
          + ("" if ok else f"  got: {got!r}"))
    fails += 0 if ok else 1


class FormDriver(FakeDriver):
    """A click sends the typed fields too, like a real form submit."""
    def click(self, label):
        try:
            self._req(self.url, urllib.parse.urlencode(
                dict(self.fields, do=label)).encode())
        except urllib.error.HTTPError:
            pass  # wrong password: a 401 page, the session stays shut


SPEC = {"user_field": "user", "password_field": "password",
        "label": "Sign in", "mfa_wait_s": 1,
        "deny_labels": ["Forgot password", "Sign up", "Sign in with SSO"]}
n = 0


def make(password=PW, cred=True, ttl=7200, now=time.time):
    global n
    n += 1
    d = os.path.join(T, str(n))
    os.makedirs(d)
    cp = os.path.join(d, "cred")
    with open(cp, "w") as f:
        f.write(password + "\n")
    c = FakeConsole(password=PW, require_login=True)
    log = AuditLog(os.path.join(d, "log"), lambda l: None)
    r = Runner(FormDriver(c.base), log, TARGET,
               [re.escape(c.base) + "/servers/srv-1"],
               ["Delete server"], Credential(cp, ttl, now) if cred else None)
    r.driver.open(c.base + "/signin")
    return c, r, d, c.base + "/servers/srv-1", [re.escape(c.base) + "/signin"]


def go(r, spec, url, pages, **k):
    try:
        sign_in(r, spec, "alice", pages, url, poll_s=0.1, **k)
    except Stop as e:
        return str(e)
    return None


# happy path: approval arrives while the runner waits
c, r, d, url, pages = make()
threading.Timer(0.4, c.approve_mfa).start()
t("signs in after MFA approval", go(r, SPEC, url, pages) is None)
t("no decoy was clicked", c.clicks == [], c.clicks)
t("session is open", len(c.sessions) == 1 and not r.stopped.is_set())
everything = open(os.path.join(d, "log", "actions.jsonl")).read()
for root, _, fs in os.walk(os.path.join(d, "log", "shots")):
    for f in fs:
        everything += open(os.path.join(root, f)).read()
t("password in no log line or shot", PW not in everything)
t("password was typed (fake console saw it)", r.driver.fields["password"] == PW)
t("log names both fields, masked", everything.count("(value masked)") >= 2
  and "alice" not in everything.replace("INPUTS: user=alice", ""), None)
t("chain intact", verify_chain(open(os.path.join(
    d, "log", "actions.jsonl")).read().splitlines()))
c.close()

# no approval: stops with the timeout text
c, r, d, url, pages = make()
t("no MFA in time stops", go(r, SPEC, url, pages)
  == "sign-in: no MFA approval in 1 s", r.reason)
c.close()

# wrong password in the file: no session, so the same timeout stop
c, r, d, url, pages = make(password="wrong")
threading.Timer(0.3, c.approve_mfa).start()
t("wrong password stops", (go(r, SPEC, url, pages) or "").startswith(
    "sign-in: no MFA"))
c.close()

# every denied label stops before anything is typed or clicked
for lab in SPEC["deny_labels"]:
    c, r, d, url, pages = make()
    s = dict(SPEC, label=lab)
    t("denied label stops: " + lab, go(r, s, url, pages)
      == "deny-listed button: " + lab)
    t("  nothing typed or clicked", r.driver.fields == {} and c.clicks == [])
    c.close()
c, r, d, url, pages = make()
r.deny = {"sign in"}
t("runner deny list stops", go(r, SPEC, url, pages)
  == "deny-listed button: Sign in")
c.close()
c, r, d, url, pages = make()
t("label not on the page stops", go(r, dict(SPEC, label="Log on"), url,
  pages) == "element not on page: Log on")
c.close()
c, r, d, url, pages = make()
t("page not in pages stops", (go(r, SPEC, url, ["x"]) or "").startswith(
    "off-list page: "))
c.close()
c, r, d, url, pages = make(cred=False)
t("no credential stops", go(r, SPEC, url, pages) == "sign-in: no credential")
c.close()
c, r, d, url, pages = make(ttl=-1)
t("expired credential stops", go(r, SPEC, url, pages) == "time box over")
t("  nothing typed", r.driver.fields == {})
c.close()

# a stop during the wait ends it at once
c, r, d, url, pages = make()
spec = dict(SPEC, mfa_wait_s=30)
threading.Timer(0.3, r.stop).start()
t0 = time.time()
res = go(r, spec, url, pages)
t("stop ends the wait at once", res == "stopped by user" and
  time.time() - t0 < 3, (res, time.time() - t0))
c.close()
sys.exit(1 if fails else 0)
PY
