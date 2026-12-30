#!/usr/bin/env bash
# #1205: audited console runner on a fake console (phase 2.3).
# Usage: bash tests/test_console_runner.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D/modules/console-runner" "$T" <<'PY'
import os, re, sys, threading, time
sys.path.insert(0, sys.argv[1])
from console_runner import (AuditLog, Credential, Runner, Stop,
                            verify_chain)
from fake_console import FakeConsole, FakeDriver
T = sys.argv[2]
fails = 0
SECRET_PW, SECRET_TOK = "Hunter2-fake-pw", "tok_FAKE_9f8e7d"


def t(name, ok, got=""):
    global fails
    print(("ok   " if ok else "FAIL ") + name
          + ("" if ok else f"  got: {got!r}"))
    fails += 0 if ok else 1


TARGET = {"server_id": "srv-1", "ip": "203.0.113.10",
          "hostname": "web1.example.test"}
DENY = ["Delete server", "Reset password"]


def make(name, ttl=7200, now=time.time):
    d = os.path.join(T, name)
    os.makedirs(d)
    cp = os.path.join(d, "cred")
    with open(cp, "w") as f:
        f.write(SECRET_PW)
    os.chmod(cp, 0o600)
    c = FakeConsole()
    host = []
    log = AuditLog(os.path.join(d, "log"), host.append,
                   [SECRET_PW, SECRET_TOK])
    allow = [re.escape(c.base) + "/servers/srv-1"]
    r = Runner(FakeDriver(c.base), log, TARGET, allow, DENY,
               Credential(cp, ttl, now))
    return c, r, host, d, cp


def raises(fn):
    try:
        fn()
    except Stop as e:
        return str(e)
    return None


# 1 happy path: approved click runs, log chains, host copy matches
c, r, host, d, cp = make("ok")
r.open(c.base + "/servers/srv-1")
r.type_into("password", SECRET_PW, "ref1")
r.type_into("token", SECRET_TOK, "ref1")
r.click("Reboot", "ref2")
t("H1 approved click reached the console",
  len(c.clicks) == 1 and "Reboot" in c.clicks[0], c.clicks)
local = open(r.log.path).read().splitlines()
t("H2 log-host copy equals local log", local == host, (local, host))
t("H3 hash chain verifies", verify_chain(local))
bad = list(local)
bad[1] = bad[1].replace("ref1", "refX")
t("H4 an edited line breaks the chain", not verify_chain(bad))
t("H5 one shot per action",
  len(os.listdir(os.path.join(d, "log", "shots"))) == len(local))
hits = []
for root, _, fs in os.walk(os.path.join(d, "log")):
    for f in fs:
        txt = open(os.path.join(root, f)).read()
        hits += [s for s in (SECRET_PW, SECRET_TOK) if s in txt]
t("H6 secret test: fake password/token in no saved file",
  not hits, hits)
t("H7 no trace file is written",
  not any("trace" in f for _, _, fs in os.walk(d) for f in fs))
c.close()

# 2 stop button ends a waiting session within 5 s
c, r, host, d, cp = make("stop")
r.open(c.base + "/servers/srv-1")
threading.Timer(0.3, r.stop).start()
t0 = time.time()
msg = raises(lambda: r.wait(30))
dt = time.time() - t0
t("S1 stop ends the wait within 5 s", msg and dt < 5, (msg, dt))
t("S2 a click after stop is refused",
  raises(lambda: r.click("Reboot", "r")) and not c.clicks, c.clicks)
c.close()

# 3 off-list page stops it (billing, and a decoy server)
c, r, host, d, cp = make("off")
msg = raises(lambda: r.open(c.base + "/account/billing"))
t("O1 billing page stops the session", msg and "off-list" in msg, msg)
c.close()
c, r, host, d, cp = make("decoy")
msg = raises(lambda: r.open(c.base + "/servers/srv-2"))
t("O2 decoy server srv-2 refused", msg and "off-list" in msg, msg)
c.close()

# 3a the allowed URL inside a longer URL does not pass (#3671)
c, r, host, d, cp = make("embed")
msg = raises(lambda: r.open(c.base + "/x?u=" + c.base + "/servers/srv-1"))
t("O4 /x?u=ALLOWED stops the session", msg and "off-list" in msg, msg)
c.close()

# 3b target mismatch even on an allowed URL pattern
c, r, host, d, cp = make("mism")
r.allow = [__import__("re").compile(r".*/servers/.*")]
msg = raises(lambda: r.open(c.base + "/servers/srv-3"))
t("O3 wrong ID/IP/hostname stops the session",
  msg and "target mismatch" in msg, msg)
c.close()

# 4 deny-listed and not-approved buttons stop it, never clicked
for name, label in (("d1", "Delete server"),
                    ("d2", "Reset password"),
                    ("d3", "Power off")):
    c, r, host, d, cp = make(name)
    r.open(c.base + "/servers/srv-1")
    msg = raises(lambda: r.click(label, "ref"))
    t("D %s stops, not clicked" % label,
      msg and not c.clicks, (msg, c.clicks))
    c.close()

# 5 credential gone after the time box
now = [1000.0]
c, r, host, d, cp = make("box", ttl=7200, now=lambda: now[0])
r.open(c.base + "/servers/srv-1")
t("C1 credential present inside the time box", os.path.exists(cp))
now[0] += 7201
msg = raises(lambda: r.click("Reboot", "ref"))
t("C2 credential deleted after the time box",
  not os.path.exists(cp), os.path.exists(cp))
t("C3 session stops at the time box",
  msg == "time box over" and not c.clicks, (msg, c.clicks))
c.close()
# 5b credential gone at every stop, inside the time box (#1199 phase 4)
c, r, host, d, cp = make("stopcred")
r.open(c.base + "/servers/srv-1")
t("S1 credential present before the stop", os.path.exists(cp))
r.stop("survey done")
t("S2 credential deleted at stop", not os.path.exists(cp))
c.close()
c, r, host, d, cp = make("failcred")
r.open(c.base + "/servers/srv-1")
msg = raises(lambda: r.click("Power off", "ref"))
t("S3 credential deleted when a deny stops the session",
  not os.path.exists(cp) and msg, (msg, os.path.exists(cp)))
c.close()
r.stop("again")
t("S4 a second stop with the file gone is no error", True)
# 4 fill_provider escapes the base and id in the patterns (#3671)
import json
import run_survey
with open(os.path.join(sys.argv[1], "providers", "fake-console.json")) as f:
    prov = run_survey.fill_provider(json.load(f), {
        "base": "http://127.0.0.1:8080", "server_id": "srv-1"})
good = "http://127.0.0.1:8080/servers/srv-1"
bad = "http://127X0.0.1:8080/servers/srv-1"
for k in ("allow_pages", "net_allow"):
    # net_allow also holds the sign-in page (#4096): F1 tests the
    # server entries only
    ents = [p for p in prov[k] if "/servers/" in p]
    t("F1 " + k + " fullmatches the page",
      bool(ents) and all(re.fullmatch(p, good) for p in ents), ents)
    t("F2 " + k + " refuses a dot-wildcard host and a longer URL",
      not any(re.fullmatch(p, x) for p in prov[k]
              for x in (bad, "http://x/?u=" + good)), prov[k])
t("F3 server_url has no backslash", "\\" not in prov["server_url"],
  prov["server_url"])
# 5 AuditLog refuses a used or symlinked dir (#3903)
def refused(path):
    try:
        AuditLog(path, lambda line: None)
    except ValueError as e:
        return str(e)
    return None


ad = os.path.join(T, "reuse")
first = AuditLog(ad, lambda line: None)
first.add("http://x/", "click", "ok", "shot text")
with open(os.path.join(ad, "actions.jsonl"), "rb") as f:
    b1 = f.read()
with open(os.path.join(ad, "shots", "0001.txt"), "rb") as f:
    b2 = f.read()
m = refused(ad)
with open(os.path.join(ad, "actions.jsonl"), "rb") as f:
    a1 = f.read()
with open(os.path.join(ad, "shots", "0001.txt"), "rb") as f:
    a2 = f.read()
t("second AuditLog on a dir with a log raises ValueError naming it",
  m is not None and ad in m, m)
t("L2 the log and the shot keep their bytes", (a1, a2) == (b1, b2))
ld = os.path.join(T, "logonly")
os.makedirs(os.path.join(ld, "shots"))
with open(os.path.join(ld, "actions.jsonl"), "w") as f:
    f.write("x\n")
m = refused(ld)
t("L2b a dir with only a log (empty shots/) is refused",
  m is not None and ld in m, m)
sd = os.path.join(T, "shotsonly")
os.makedirs(os.path.join(sd, "shots"))
with open(os.path.join(sd, "shots", "0001.txt"), "w") as f:
    f.write("x")
m = refused(sd)
t("L3 a dir whose shots/ holds a file is refused", m is not None and sd in m, m)
real = os.path.join(T, "realdir")
os.makedirs(real)
ln = os.path.join(T, "linkdir")
os.symlink(real, ln)
m = refused(ln)
t("L4 a symlinked dir is refused", m is not None and ln in m, m)
nd = os.path.join(T, "newdir")
AuditLog(nd, lambda line: None)
t("L5 a new dir is made 0700", (os.stat(nd).st_mode & 0o777) == 0o700,
  oct(os.stat(nd).st_mode))
ed = os.path.join(T, "emptydir")
os.makedirs(ed, mode=0o700)
t("L6 an existing empty dir is accepted", refused(ed) is None)
sys.exit(1 if fails else 0)
PY
