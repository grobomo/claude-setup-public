#!/usr/bin/env bash
# #3582: change_summary.py prints target, approved change line and the
# `change done ID HASH12` line for a good change session (run_survey.py
# then run_change.py on the fake console); exit 2 and no change done line
# for an edited log line, a log whose last action is not "change done", a
# log that ends in a STOP line, a wrong IP or a missing log.
# Usage: bash tests/test_console_change_summary.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D" "$T" <<'PY'
import json, os, shutil, subprocess, sys
D, T = sys.argv[1], sys.argv[2]
M = os.path.join(D, "modules", "console-runner")
sys.path.insert(0, M)
from console_runner import AuditLog
from fake_console import FakeConsole
fails = 0
HOST = "web1.example.test"
KEY = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIexampleexampleexampleexample test@example"
kf = os.path.join(T, "key.pub")
open(kf, "w").write(KEY + "\n")


def t(name, ok, got=""):
    global fails
    print(("ok   " if ok else "FAIL ") + name
          + ("" if ok else f"  got: {got!r}"))
    fails += 0 if ok else 1


def run(script, *args):
    return subprocess.run([sys.executable, "-I", os.path.join(M, script)]
                          + list(args), capture_output=True, text=True)


RC = os.path.join(D, "tools", "render-consent")
consent = subprocess.run([RC, "no-billing"], capture_output=True,
                         text=True).stdout.strip().splitlines()[-1]
prov = os.path.join(M, "providers", "fake-console.json")
c = FakeConsole()
SD, C = os.path.join(T, "s"), os.path.join(T, "c")


def last_hash(d):
    return json.loads(open(os.path.join(d, "actions.jsonl"))
                      .read().splitlines()[-1])["hash"]


try:
    r = run("run_survey.py", "--driver", "fake", "--provider", prov,
            "--profile", "no-billing", "--accepted", consent,
            "--server-id", "srv-1", "--ip", "203.0.113.10",
            "--hostname", HOST, "--base", c.base, "--render-consent", RC,
            "--sink-file", os.path.join(T, "s.sink"), "--out", SD)
    t("survey setup exits 0", r.returncode == 0, r.stderr)
    want = run("run_change.py", "--print-line", "--server-id", "srv-1",
               "--pubkey-file", kf).stdout.strip()
    r = run("run_change.py", "--driver", "fake", "--provider", prov,
            "--server-id", "srv-1", "--ip", "203.0.113.10",
            "--hostname", HOST, "--base", c.base, "--pubkey-file", kf,
            "--survey", SD, "--survey-ok",
            "survey ok srv-1 " + last_hash(SD)[:12], "--approved", want,
            "--sink-file", os.path.join(T, "c.sink"), "--out", C)
    t("change setup exits 0", r.returncode == 0, r.stderr)

    def summary(d, ip="203.0.113.10"):
        return run("change_summary.py", "--change", d, "--server-id",
                   "srv-1", "--ip", ip, "--hostname", HOST)

    def copy(name, edit):
        d = os.path.join(T, name)
        shutil.copytree(C, d)
        p = os.path.join(d, "actions.jsonl")
        ls = edit(open(p).read().splitlines())
        open(p, "w").write("\n".join(ls) + "\n")
        return d

    r = summary(C)
    out = r.stdout.splitlines()
    t("good: exit 0", r.returncode == 0, (r.returncode, r.stderr))
    t("good: target line",
      "target srv-1 203.0.113.10 " + HOST in out, out)
    t("good: approved change line", "approved " + want in out, out)
    t("good: last line is change done ID HASH12",
      bool(out) and out[-1] == "change done srv-1 " + last_hash(C)[:12],
      out)

    def edit_line(ls):
        rec = json.loads(ls[2])
        rec["url"] = "http://127.0.0.1:1/other"
        ls[2] = json.dumps(rec, sort_keys=True)
        return ls
    r = summary(copy("edited", edit_line))
    t("edited line: exit 2", r.returncode == 2, r.returncode)
    t("edited line: names the broken chain",
      "chain is broken" in r.stderr, r.stderr)
    t("edited line: no change done line",
      "change done" not in r.stdout, r.stdout)

    r = summary(copy("cut", lambda ls: ls[:-2]))
    t("last action not change done: exit 2, no done line",
      r.returncode == 2 and "change done" not in r.stdout,
      (r.returncode, r.stdout))
    r = summary(copy("nosess", lambda ls: ls[:-1]))
    t("no session closed line (change done last): exit 2, no done line",
      r.returncode == 2 and "change done" not in r.stdout,
      (r.returncode, r.stdout))
    t("good log ends in session closed", json.loads(open(os.path.join(
        C, "actions.jsonl")).read().splitlines()[-1])["action"]
      == "session closed")
    c.keep_open_after_stop = True
    K = os.path.join(T, "k")
    r = run("run_change.py", "--driver", "fake", "--provider", prov,
            "--server-id", "srv-1", "--ip", "203.0.113.10",
            "--hostname", HOST, "--base", c.base, "--pubkey-file", kf,
            "--survey", SD, "--survey-ok",
            "survey ok srv-1 " + last_hash(SD)[:12], "--approved", want,
            "--out", K)
    c.keep_open_after_stop = False
    t("keep-open change exits 2", r.returncode == 2, r.returncode)
    r = summary(K)
    t("session still open: exit 2, no done line",
      r.returncode == 2 and "change done" not in r.stdout,
      (r.returncode, r.stdout))

    s = os.path.join(T, "stop")
    lg = AuditLog(s, lambda l: None)
    lg.add("", "change start: add-ssh-key, survey 000000000000", "change")
    lg.add("", "target srv-1 203.0.113.10 " + HOST, "change")
    lg.add("", "click Add SSH key", want)
    lg.add("", "STOP: target mismatch on ip", "-")
    r = summary(s)
    t("ends in STOP line: exit 2, no done line",
      r.returncode == 2 and "change done" not in r.stdout,
      (r.returncode, r.stdout))

    def chained(name, extra):
        """C plus extra (action, approval) records before the end."""
        d = os.path.join(T, name)
        ls = open(os.path.join(C, "actions.jsonl")).read().splitlines()
        os.makedirs(d)
        lg = AuditLog(d, lambda l: None)
        for x in ls[:-2]:
            r_ = json.loads(x)
            lg.add(r_["url"], r_["action"], r_["approval"])
        for act, appr in extra:
            lg.add("", act, appr)
        for x in ls[-2:]:
            r_ = json.loads(x)
            lg.add(r_["url"], r_["action"], r_["approval"])
        return d
    r = summary(chained("same", []))
    t("rebuilt copy of the good log: exit 0 (fixture check)",
      r.returncode == 0, (r.returncode, r.stderr))
    r = summary(chained("xclick", [("click Reboot", want)]))
    t("extra click Reboot: exit 2, no done line",
      r.returncode == 2 and "change done" not in r.stdout,
      (r.returncode, r.stdout))
    r = summary(chained("xtype", [("type into note (value masked)", want)]))
    t("second type record: exit 2, no done line",
      r.returncode == 2 and "change done" not in r.stdout,
      (r.returncode, r.stdout))

    r = summary(C, ip="198.51.100.9")
    t("wrong IP: exit 2, no done line", r.returncode == 2
      and "change done" not in r.stdout, (r.returncode, r.stdout))

    # sign-in block (#4196): taken exactly, other extras still refused
    import threading, time
    PW = "Fake-Sign1n-pw-91"
    cred = os.path.join(T, "cred")
    open(cred, "w").write(PW + "\n")
    os.chmod(cred, 0o600)
    lc = FakeConsole(password=PW, require_login=True)
    stop = threading.Event()

    def appr():
        while not stop.is_set():
            lc.approve_mfa()
            time.sleep(0.1)
    th = threading.Thread(target=appr, daemon=True)
    th.start()
    SI = os.path.join(T, "si")
    r = run("run_change.py", "--driver", "fake", "--provider", prov,
            "--server-id", "srv-1", "--ip", "203.0.113.10",
            "--hostname", HOST, "--base", lc.base, "--pubkey-file", kf,
            "--survey", SD, "--survey-ok",
            "survey ok srv-1 " + last_hash(SD)[:12], "--approved", want,
            "--credential", cred, "--sign-in-user", "alice", "--out", SI)
    stop.set(); th.join(); lc.close()
    t("signed-in change setup exits 0", r.returncode == 0, r.stderr)
    r = summary(SI)
    t("signed-in log: change done line, exit 0",
      r.returncode == 0 and r.stdout.splitlines()[-1]
      == "change done srv-1 " + last_hash(SI)[:12], (r.stdout, r.stderr))
    t("signed-in log: approved line is the change line, not sign-in",
      "approved " + want in r.stdout.splitlines(), r.stdout)

    def rebuilt(name, src, edit):
        d = os.path.join(T, name)
        os.makedirs(d)
        lg = AuditLog(d, lambda l: None)
        for r_ in edit([json.loads(x) for x in open(os.path.join(
                src, "actions.jsonl")).read().splitlines()]):
            lg.add(r_["url"], r_["action"], r_["approval"])
        return d

    def ins(at, rec):
        def f(rs):
            return rs[:at] + [rec] + rs[at:]
        return f
    ex = lambda a, p: {"url": "", "action": a, "approval": p}
    r = summary(rebuilt("si_same", SI, lambda rs: rs))
    t("rebuilt signed-in log: exit 0 (fixture check)",
      r.returncode == 0, (r.returncode, r.stderr))
    r = summary(rebuilt("si_xclick", SI, ins(7, ex("click Reboot", want))))
    t("sign-in block plus extra click: exit 2, no done line",
      r.returncode == 2 and "change done" not in r.stdout, r.stderr)
    r = summary(rebuilt("si_xtype", SI, ins(
        7, ex("type into note (value masked)", want))))
    t("sign-in block plus extra type: exit 2, no done line",
      r.returncode == 2 and "change done" not in r.stdout, r.stderr)
    r = summary(rebuilt("si_xsign", SI, ins(
        6, ex("click Sign in", "sign-in"))))
    t("a second sign-in click after the block: exit 2",
      r.returncode == 2 and "change done" not in r.stdout, r.stderr)
    r = summary(rebuilt("si_badappr", SI, lambda rs: [
        dict(x, approval=want) if i == 2 else x for i, x in enumerate(rs)]))
    t("sign-in block with a wrong approval: exit 2",
      r.returncode == 2 and "sign-in block" in r.stderr, r.stderr)
    r = summary(rebuilt("si_nopw", SI, lambda rs: rs[:5] + rs[6:]))
    t("sign-in block cut short: exit 2",
      r.returncode == 2 and "change done" not in r.stdout, r.stderr)

    r = summary(os.path.join(T, "nope"))
    t("missing log: exit 2", r.returncode == 2, r.returncode)
finally:
    c.close()
print("failures: %d" % fails)
sys.exit(1 if fails else 0)
PY
