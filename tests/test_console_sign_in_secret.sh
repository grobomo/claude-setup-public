#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #1199 (plan console-session-sign-in, phase 3): the secret test for the
# sign-in step. A fake password is typed by sign_in.py; the session ends
# in each way (signed in, MFA timeout, wrong label, denied label, time
# box over, stop). After each end the password (plain, URL-encoded,
# base64, reversed) is in no file under the session dir, no log-host
# sink line and no Stop reason. Mutation caught: dropping the
# secrets.append of the typed password (the registration of the secret
# with the audit log). Not caught: dropping only the masking step; the
# plain form is then still masked by the registered secret.
# Usage: bash tests/test_console_sign_in_secret.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D/modules/console-runner" "$T" <<'PY'
import base64, os, re, sys, threading, time, urllib.error, urllib.parse
sys.path.insert(0, sys.argv[1])
from console_runner import AuditLog, Credential, Runner, Stop
from fake_console import FakeConsole, FakeDriver
import sign_in as si
T = sys.argv[2]
fails = 0
PW = "Fake-Sign1n-pw-77"
FORMS = [PW, urllib.parse.quote(PW, safe=""), urllib.parse.quote_plus(PW),
         base64.b64encode(PW.encode()).decode(), PW[::-1]]
TARGET = {"server_id": "srv-1", "ip": "203.0.113.10",
          "hostname": "web1.example.test"}
SPEC = {"user_field": "user", "password_field": "password",
        "label": "Sign in", "mfa_wait_s": 1,
        "deny_labels": ["Forgot password", "Sign up"]}


def t(name, ok, got=""):
    global fails
    print(("ok   " if ok else "FAIL ") + name
          + ("" if ok else f"  got: {got!r}"))
    fails += 0 if ok else 1


class FormDriver(FakeDriver):
    def click(self, label):
        try:
            self._req(self.url, urllib.parse.urlencode(
                dict(self.fields, do=label)).encode())
        except urllib.error.HTTPError:
            pass


n = 0


def run(case, spec=SPEC, ttl=7200, approve=None, stop=None):
    """One session; returns (dir, sink lines, stop reason or None)."""
    global n
    n += 1
    d = os.path.join(T, str(n))
    os.makedirs(d)
    cp = os.path.join(d, "cred")
    with open(cp, "w") as f:
        f.write(PW + "\n")
    c = FakeConsole(password=PW, require_login=True)
    sink = []
    log = AuditLog(os.path.join(d, "log"), sink.append)
    r = Runner(FormDriver(c.base), log, TARGET,
               [re.escape(c.base) + "/servers/srv-1"], ["Delete server"],
               Credential(cp, ttl, time.time))
    r.driver.open(c.base + "/signin")
    if approve:
        threading.Timer(approve, c.approve_mfa).start()
    if stop:
        threading.Timer(stop, r.stop).start()
    reason = None
    try:
        si.sign_in(r, spec, "alice", [re.escape(c.base) + "/signin"],
                   c.base + "/servers/srv-1", poll_s=0.1)
    except Stop as e:
        reason = str(e)
    c.close()
    return d, sink, reason, r


def leaks(d, sink, reason, r):
    """Where any form of the password shows up, apart from the credential
    file itself (that file is the one place it lives)."""
    text = {"sink": "\n".join(sink), "reason": reason or "",
            "stop reason": getattr(r, "reason", "") or ""}
    for root, _, fs in os.walk(os.path.join(d, "log")):
        for f in fs:
            p = os.path.join(root, f)
            text[p] = open(p, errors="replace").read()
    return [k for k, v in text.items() if any(x in v for x in FORMS)]


cases = {
    # timers fire at 0.3 s; the MFA wait is long so a busy host cannot
    # make "signed in" time out before the approval arrives
    "signed in": dict(spec=dict(SPEC, mfa_wait_s=20), approve=0.3),
    "MFA timeout": dict(),
    "denied label": dict(spec=dict(SPEC, label="Sign up")),
    "wrong label": dict(spec=dict(SPEC, label="Log on")),
    "time box over": dict(ttl=-1),
    "stopped while waiting": dict(spec=dict(SPEC, mfa_wait_s=30), stop=0.3),
}
for name, kw in cases.items():
    d, sink, reason, r = run(name, **kw)
    t(name + ": session ended as expected", (reason is None) == (
        name == "signed in"), reason)
    t(name + ": password in no log file, sink line or reason",
      leaks(d, sink, reason, r) == [], leaks(d, sink, reason, r))
# the check must see a leak: plant one in a shot
d, sink, reason, r = run("plant", spec=dict(SPEC, mfa_wait_s=20),
                         approve=0.3)
os.makedirs(os.path.join(d, "log", "shots"), exist_ok=True)
with open(os.path.join(d, "log", "shots", "9999.txt"), "w") as f:
    f.write("x " + FORMS[1] + " y")
t("the search finds a planted URL-encoded copy",
  leaks(d, sink, reason, r) != [])
sys.exit(1 if fails else 0)
PY
