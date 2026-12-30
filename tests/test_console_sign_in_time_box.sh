#!/usr/bin/env bash
# #4161 (pin of #1199): the credential time box ends the MFA wait. A fake
# clock jumps 2 h after the sign-in click; sign_in stops at once with
# "time box over", the credential file is gone, the log ends in a STOP
# line, the password is in no log line or shot, and the chain verifies.
# Usage: bash tests/test_console_sign_in_time_box.sh
. "$(dirname "$0")/lib/hermetic-header.sh"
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
    def click(self, label):
        try:
            self._req(self.url, urllib.parse.urlencode(
                dict(self.fields, do=label)).encode())
        except urllib.error.HTTPError:
            pass


SPEC = {"user_field": "user", "password_field": "password",
        "label": "Sign in", "mfa_wait_s": 5,
        "deny_labels": ["Forgot password", "Sign up", "Sign in with SSO"]}
skew = [0]
now = lambda: time.time() + skew[0]
cp = os.path.join(T, "cred")
with open(cp, "w") as f:
    f.write(PW + "\n")
c = FakeConsole(password=PW, require_login=True)
log = AuditLog(os.path.join(T, "log"), lambda l: None)
r = Runner(FormDriver(c.base), log, TARGET,
           [re.escape(c.base) + "/servers/srv-1"], ["Delete server"],
           Credential(cp, 7200, now))
r.driver.open(c.base + "/signin")
url = c.base + "/servers/srv-1"
# the clock moves 2 h ahead shortly after the sign-in click; no approval
def jump():
    skew[0] = 7200
threading.Timer(0.5, jump).start()
t0 = time.time()
res = None
try:
    sign_in(r, SPEC, "alice", [re.escape(c.base) + "/signin"], url,
            poll_s=0.1)
except Stop as e:
    res = str(e)
dt = time.time() - t0
t("time box ends the MFA wait", res == "time box over", res)
t("  in under 5 s (not the 5 s MFA timeout)", dt < 4.5, dt)
t("credential file is gone", not os.path.exists(cp))
t("no session was opened", not c.sessions)
lines = open(os.path.join(T, "log", "actions.jsonl")).read().splitlines()
t("last log line is STOP: time box over",
  "STOP: time box over" in lines[-1], lines[-1])
everything = "\n".join(lines)
for root, _, fs in os.walk(os.path.join(T, "log", "shots")):
    for f in fs:
        everything += open(os.path.join(root, f)).read()
t("password in no log line or shot", PW not in everything)
t("chain verifies", verify_chain(lines))
c.close()

# #4207: the box mounts the file read-only, so os.remove raises OSError
# after the deadline; the time box must still end sign_in and Runner.open.
real_remove = os.remove
def ro_remove(p, *a, **k):
    raise OSError(30, "Read-only file system", p)
cp2 = os.path.join(T, "cred2")
with open(cp2, "w") as f:
    f.write(PW + "\n")
c = FakeConsole(password=PW, require_login=True)
skew[0] = 0
log2 = AuditLog(os.path.join(T, "log2"), lambda l: None)
cred2 = Credential(cp2, 7200, now)
r2 = Runner(FormDriver(c.base), log2, TARGET,
            [re.escape(c.base) + "/servers/srv-1"], ["Delete server"], cred2)
r2.driver.open(c.base + "/signin")
skew[0] = 7200
os.remove = ro_remove
try:
    res = None
    try:
        sign_in(r2, SPEC, "alice", [re.escape(c.base) + "/signin"],
                c.base + "/servers/srv-1", poll_s=0.1)
    except Stop as e:
        res = str(e)
    t("read-only file: sign_in stops with time box over", res == "time box over", res)
    t("  expire_if_due is true though remove failed", cred2.expire_if_due() is True)
    t("  the file is still there (host deletes it)", os.path.exists(cp2))
    r3 = Runner(FormDriver(c.base), AuditLog(os.path.join(T, "log3"), lambda l: None),
                TARGET, [re.escape(c.base) + "/servers/srv-1"], ["Delete server"], cred2)
    res = None
    try:
        r3.open(c.base + "/servers/srv-1")
    except Stop as e:
        res = str(e)
    t("read-only file: a later Runner.open stops with time box over", res == "time box over", res)
finally:
    os.remove = real_remove
c.close()
sys.exit(1 if fails else 0)
PY
