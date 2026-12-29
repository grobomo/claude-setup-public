#!/usr/bin/env bash
# #3492: log_sender.py check compares a session's local audit log
# with the log-host (syslog) copy. Cases: match, edited line, dropped
# last line, extra line, wrong --final, missing file, empty local log (#3505).
# #3559: a copy that holds several sessions (each chain restarts at seq 1).
# Usage: bash tests/test_console_log_check.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D" "$T" <<'PY'
import json, os, subprocess, sys
D, T = sys.argv[1], sys.argv[2]
M = os.path.join(D, "modules", "console-runner")
sys.path.insert(0, M)
from fake_console import FakeConsole
fails = 0


def t(name, ok, got=""):
    global fails
    print(("ok   " if ok else "FAIL ") + name
          + ("" if ok else f"  got: {got!r}"))
    fails += 0 if ok else 1


consent = subprocess.run([os.path.join(D, "tools", "render-consent"),
                          "no-billing"], capture_output=True,
                         text=True).stdout.strip().splitlines()[-1]
c = FakeConsole()
out = os.path.join(T, "run")
r = subprocess.run(
    [sys.executable, "-I", os.path.join(M, "run_survey.py"),
     "--driver", "fake",
     "--provider", os.path.join(M, "providers", "fake-console.json"),
     "--profile", "no-billing", "--accepted", consent,
     "--server-id", "srv-1", "--ip", "203.0.113.10",
     "--hostname", "web1.example.test", "--base", c.base,
     "--render-consent", os.path.join(D, "tools", "render-consent"),
     "--sink-file", os.path.join(T, "sink"), "--out", out],
    capture_output=True, text=True)
L = os.path.join(out, "actions.jsonl")
lines = open(L).read().splitlines()
t("survey run made lines", r.returncode == 0 and len(lines) >= 3,
  (r.returncode, r.stderr))
last = json.loads(lines[-1])["hash"]


def syslog(ls, path):
    with open(path, "w") as f:
        for i, ln in enumerate(ls):
            f.write("Dec 27 10:00:%02d host sshd[1]: other line\n" % i)
            f.write("Dec 27 10:00:%02d host console-runner: %s\n" % (i, ln))
        f.write("Dec 27 10:01:00 host cron[2]: console-runner is a word\n")
    return path


def chk(name, ls, *extra, local=L, received=None):
    p = received or syslog(ls, os.path.join(T, name))
    r = subprocess.run([sys.executable, "-I",
                        os.path.join(M, "log_sender.py"), "check",
                        "--local", local, "--received", p, *extra],
                       capture_output=True, text=True)
    return r.returncode, (r.stdout + r.stderr).strip()


rc, o = chk("same", lines)
t("same exits 0", rc == 0, (rc, o))
t("one line names count and last hash",
  len(o.splitlines()) == 1 and str(len(lines)) in o and last in o, o)
rc, o = chk("final-ok", lines, "--final", last)
t("matching --final exits 0", rc == 0, (rc, o))

e = list(lines)
rec = json.loads(e[1])
rec["action"] += "x"
e[1] = json.dumps(rec, sort_keys=True)
rc, o = chk("edit", e)
t("edited line: exit 1 naming seq 2", rc == 1 and "seq 2" in o, (rc, o))

rc, o = chk("drop", lines[:-1])
n = json.loads(lines[-1])["seq"]
t("dropped last line: exit 1 naming its seq",
  rc == 1 and ("seq %s" % n) in o, (rc, o))

extra = dict(json.loads(lines[-1]), seq=n + 1)
rc, o = chk("extra", lines + [json.dumps(extra, sort_keys=True)])
t("extra line: exit 1 naming its seq",
  rc == 1 and ("seq %s" % (n + 1)) in o, (rc, o))

rc, o = chk("final-bad", lines, "--final", "0" * 64)
t("wrong --final exits 1", rc == 1, (rc, o))
rc, o = chk("x", lines, received=os.path.join(T, "nope"))
t("missing received exits 2", rc == 2, (rc, o))
rc, o = chk("same", lines, local=os.path.join(T, "nope"))
t("missing local exits 2", rc == 2, (rc, o))
empty = os.path.join(T, "empty-local")
open(empty, "w").close()
rc, o = chk("empty-recv", [], local=empty)
t("empty local + empty received: exit 2, says local log is empty",
  rc == 2 and "local log is empty" in o, (rc, o))
rc, o = chk("empty-recv2", [], local=L)
t("local with lines + empty received exits 1", rc == 1, (rc, o))

# --- #3559: one received copy holding several sessions ---
from console_runner import AuditLog


def session(name, n):
    d = os.path.join(T, name)
    got = []
    al = AuditLog(d, got.append)
    for i in range(n):
        al.add("http://x/%s" % name, "act%d" % i, "ok")
    return os.path.join(d, "actions.jsonl"), got


CL, chg = session("change", 4)
_, third = session("third", 3)
clast = json.loads(chg[-1])["hash"]
multi = lines + chg
rc, o = chk("m-chg", multi, local=CL)
t("change session in survey+change copy: exit 0, count and last hash",
  rc == 0 and len(o.splitlines()) == 1 and "4 lines" in o and clast in o,
  (rc, o))
rc, o = chk("m-sv", multi)
t("survey session in the same copy: exit 0, survey count",
  rc == 0 and ("%d lines" % len(lines)) in o and last in o, (rc, o))
rc, o = chk("m-3", multi + third, local=CL)
t("change session with one more session after it: exit 0", rc == 0, (rc, o))
rc, o = chk("m-3b", multi + third)
t("survey session with two sessions after it: exit 0", rc == 0, (rc, o))
rc, o = chk("m-miss", lines + chg[:2] + chg[3:] + third, local=CL)
t("middle line of change session missing: exit 1 naming seq 3",
  rc == 1 and "seq 3" in o, (rc, o))
rc, o = chk("m-nofirst", lines + chg[1:], local=CL)
t("no received line equals first local line: exit 1 naming seq 1",
  rc == 1 and "seq 1" in o, (rc, o))
rc, o = chk("m-extra", lines + chg + [json.dumps(
    dict(json.loads(chg[-1]), seq=5), sort_keys=True)], local=CL)
t("extra non-restart line after the change session: exit 1 naming seq 5",
  rc == 1 and "seq 5" in o, (rc, o))

# --- #3946: the received copy matches the local log but the chain is bad ---
def same_copy(name, ls):
    lp = os.path.join(T, name + "-local")
    open(lp, "w").write("\n".join(ls) + "\n")
    return chk(name, ls, local=lp)


bad = list(lines)
rec = json.loads(bad[1])
rec["hash"] = "f" * 64
bad[1] = json.dumps(rec, sort_keys=True)
rc, o = same_copy("c-badhash", bad)
t("both copies equal, one hash does not verify: exit 1, one line, no OK",
  rc == 1 and len(o.splitlines()) == 1 and "chain" in o
  and "seq 2" in o and "OK" not in o, (rc, o))
nh = list(lines)
rec = json.loads(nh[1])
del rec["hash"]
nh[1] = json.dumps(rec, sort_keys=True)
rc, o = same_copy("c-nohash", nh)
t("middle line without hash: exit 2, one check: line, no traceback",
  rc == 2 and len(o.splitlines()) == 1 and o.startswith("check:")
  and "Traceback" not in o, (rc, o))
sys.exit(1 if fails else 0)
PY
