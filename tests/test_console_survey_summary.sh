#!/usr/bin/env bash
# #3542: survey_summary.py prints target, pages opened and the
# `survey ok ID HASH12` line for a good survey session (run_survey.py on
# the fake console); exit 2 and no survey ok line for an edited log
# line, a log that does not end in "survey done", a wrong target or a
# missing log.
# Usage: bash tests/test_console_survey_summary.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D" "$T" <<'PY'
import hashlib, json, os, shutil, subprocess, sys, threading, time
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


line = subprocess.run([os.path.join(D, "tools", "render-consent"),
                       "no-billing"], capture_output=True,
                      text=True).stdout.strip().splitlines()[-1]
c = FakeConsole()
S = os.path.join(T, "s")
r = subprocess.run(
    [sys.executable, "-I", os.path.join(M, "run_survey.py"),
     "--driver", "fake",
     "--provider", os.path.join(M, "providers", "fake-console.json"),
     "--profile", "no-billing", "--accepted", line,
     "--server-id", "srv-1", "--ip", "203.0.113.10",
     "--hostname", "web1.example.test", "--base", c.base,
     "--render-consent", os.path.join(D, "tools", "render-consent"),
     "--sink-file", os.path.join(T, "sink"), "--out", S],
    capture_output=True, text=True)
t("survey setup exits 0", r.returncode == 0, r.stderr)


def summary(d, ip="203.0.113.10", *extra):
    return subprocess.run(
        [sys.executable, "-I", os.path.join(M, "survey_summary.py"),
         "--survey", d, "--server-id", "srv-1", "--ip", ip,
         "--hostname", "web1.example.test", *extra],
        capture_output=True, text=True)


def copy(name, edit, src=None):
    d = os.path.join(T, name)
    shutil.copytree(src or S, d)
    p = os.path.join(d, "actions.jsonl")
    ls = open(p).read().splitlines()
    ls = edit(ls)
    open(p, "w").write("\n".join(ls) + "\n")
    return d


def tail(name, actions):
    """Copy S, drop its last line (session closed), append ACTIONS,
    re-chained so the hash chain stays valid."""
    def edit(ls):
        ls = ls[:-1]
        prev = json.loads(ls[-1])["hash"]
        for a in actions:
            rec = {"seq": len(ls) + 1, "ts": 1.0, "url": "-", "action": a,
                   "approval": "-", "shot": "-", "prev": prev}
            rec["hash"] = hashlib.sha256(
                json.dumps(rec, sort_keys=True).encode()).hexdigest()
            prev = rec["hash"]
            ls.append(json.dumps(rec, sort_keys=True))
        return ls
    return copy(name, edit)


def inject(name, action, src=None, at=2):
    """Copy S with ACTION inserted before 'survey done', re-chained."""
    def edit(ls):
        out, prev = [], None
        acts = [json.loads(x) for x in ls]
        acts.insert(len(acts) - at, dict(acts[1], action=action))
        for i, rec in enumerate(acts, 1):
            rec = {k: v for k, v in rec.items() if k != "hash"}
            rec["seq"] = i
            if prev is not None:
                rec["prev"] = prev
            rec["hash"] = hashlib.sha256(json.dumps(
                {k: v for k, v in rec.items()},
                sort_keys=True).encode()).hexdigest()
            prev = rec["hash"]
            out.append(json.dumps(rec, sort_keys=True))
        return out
    return copy(name, edit, src)


def rechain(recs):
    out, prev = [], "0" * 64
    for i, rec in enumerate(recs, 1):
        rec = {k: v for k, v in rec.items() if k != "hash"}
        rec["seq"], rec["prev"] = i, prev
        rec["hash"] = hashlib.sha256(
            json.dumps(rec, sort_keys=True).encode()).hexdigest()
        prev = rec["hash"]
        out.append(json.dumps(rec, sort_keys=True))
    return out


try:
    last = json.loads(open(os.path.join(S, "actions.jsonl"))
                      .read().splitlines()[-1])["hash"]
    r = summary(S)
    out = r.stdout.splitlines()
    t("good: exit 0", r.returncode == 0, (r.returncode, r.stderr))
    t("good: target line", "target srv-1 203.0.113.10 web1.example.test"
      in out, out)
    t("good: one page opened", "pages opened 1" in out, out)
    t("good: last line is survey ok ID HASH12",
      bool(out) and out[-1] == "survey ok srv-1 " + last[:12], out)

    def edit_line(ls):
        rec = json.loads(ls[2])
        rec["url"] = "http://127.0.0.1:1/other"
        ls[2] = json.dumps(rec, sort_keys=True)
        return ls
    r = summary(copy("edited", edit_line))
    t("edited line: exit 2", r.returncode == 2, r.returncode)
    t("edited line: names the broken chain",
      "chain is broken" in r.stderr, r.stderr)
    t("edited line: no survey ok line", "survey ok" not in r.stdout, r.stdout)

    r = summary(copy("cut", lambda ls: ls[:-2]))
    t("last line not survey done: exit 2", r.returncode == 2,
      r.returncode)
    t("last line not survey done: says so", "survey done" in r.stderr
      and "survey ok" not in r.stdout, (r.stdout, r.stderr))

    r = summary(S, ip="198.51.100.9")
    t("wrong IP: exit 2, no ok line", r.returncode == 2
      and "survey ok" not in r.stdout, (r.returncode, r.stdout))

    r = summary(os.path.join(T, "nope"))
    t("missing log: exit 2", r.returncode == 2, r.returncode)

    t("good log ends in session closed", json.loads(open(os.path.join(
        S, "actions.jsonl")).read().splitlines()[-1])["action"]
      == "session closed")
    A = "--allow-unchecked-session"
    for nm, acts in (("skipped", ["session check skipped: driver cannot "
                                  "check"]), ("bare survey done", [])):
        d = tail(nm.replace(" ", "_"), acts)
        r = summary(d)
        t(nm + ": exit 2", r.returncode == 2, r.returncode)
        t(nm + ": no survey ok line", "survey ok" not in r.stdout,
          r.stdout)
        t(nm + ": names the logout check", "logout check" in r.stderr,
          r.stderr)
        r = summary(d, "203.0.113.10", A)
        out = r.stdout.splitlines()
        t(nm + " + flag: exit 0", r.returncode == 0, r.stderr)
        t(nm + " + flag: says check not done, ok line last",
          "logout check not done" in out and out[-1].startswith(
              "survey ok srv-1 "), out)
    r = summary(S, "203.0.113.10", A)
    t("closed + flag: no unchecked note", r.returncode == 0
      and "logout check not done" not in r.stdout, r.stdout)
    d = tail("open", ["session still open"])
    for extra in ((), (A,)):
        r = summary(d, "203.0.113.10", *extra)
        t("session still open %s: exit 2, no ok line" % (extra or "plain"),
          r.returncode == 2 and "survey ok" not in r.stdout,
          (r.returncode, r.stdout))
    for nm, act in (("click", "click Add SSH key"),
                    ("type", "type into key (value masked)")):
        r = summary(inject("inj_" + nm, act), "203.0.113.10")
        t(nm + " line: exit 2", r.returncode == 2, (r.returncode, r.stderr))
        t(nm + " line: stderr names it", act in r.stderr
          and "read-only" in r.stderr, r.stderr)
        t(nm + " line: no survey ok line", "survey ok" not in r.stdout,
          r.stdout)
    # signed-in survey (#4143): one sign-in block is accepted, nothing more
    PW = "Fake-Sign1n-pw-55"
    cred = os.path.join(T, "cred")
    open(cred, "w").write(PW + "\n")
    os.chmod(cred, 0o600)  # the sign-in check needs 0600 whatever the umask
    prov = json.load(open(os.path.join(M, "providers", "fake-console.json")))
    prov["sign_in"]["mfa_wait_s"] = 30  # approval is prompt; slack for a busy host
    pf = os.path.join(T, "p.json")
    json.dump(prov, open(pf, "w"))
    lc = FakeConsole(password=PW, require_login=True)
    stop = threading.Event()

    def appr():
        while not stop.is_set():
            lc.approve_mfa()
            time.sleep(0.1)
    th = threading.Thread(target=appr, daemon=True)
    th.start()
    S2 = os.path.join(T, "s2")
    r = subprocess.run(
        [sys.executable, "-I", os.path.join(M, "run_survey.py"),
         "--driver", "fake", "--provider", pf,
         "--profile", "no-billing", "--accepted", line,
         "--server-id", "srv-1", "--ip", "203.0.113.10",
         "--hostname", "web1.example.test", "--base", lc.base,
         "--render-consent", os.path.join(D, "tools", "render-consent"),
         "--sink-file", os.path.join(T, "sink2"), "--out", S2,
         "--credential", cred, "--sign-in-user", "alice"],
        capture_output=True, text=True)
    stop.set(); th.join(); lc.close()
    t("signed-in survey setup exits 0", r.returncode == 0, r.stderr)
    r = summary(S2)
    t("sign-in block: accepted, survey ok line",
      r.returncode == 0 and r.stdout.splitlines()[-1].startswith(
          "survey ok srv-1 "), (r.stdout, r.stderr))
    t("sign-in block: pages opened counts only open lines",
      "pages opened 1" in r.stdout.splitlines(), r.stdout)
    for nm, act in (("click", "click Add SSH key"),
                    ("type", "type into key (value masked)")):
        r = summary(inject("si_" + nm, act, S2))
        t("one more %s after the sign-in block: exit 2" % nm,
          r.returncode == 2 and "survey ok" not in r.stdout,
          (r.returncode, r.stdout))
        t("one more %s: stderr names it" % nm,
          act in r.stderr and "read-only" in r.stderr, r.stderr)

    def edit_block(fn):
        def edit(ls):
            recs = [json.loads(x) for x in ls]
            fn(recs)
            return rechain(recs)
        return edit
    cases = (
        ("approval changed", lambda rs: rs[3].update(approval="survey")),
        ("signed-in line missing", lambda rs: rs.__delitem__(5)),
        ("second click in the block", lambda rs: rs[3].update(
            action="click Delete server")),
        ("third type, no click", lambda rs: rs[4].update(
            action="type into extra (value masked)")),
        ("click before type", lambda rs: rs.insert(2, rs.pop(4))),
    )
    for nm, fn in cases:
        r = summary(copy("b_" + nm.replace(" ", "_"), edit_block(fn), S2))
        t("bad block (%s): exit 2, no ok line" % nm,
          r.returncode == 2 and "survey ok" not in r.stdout,
          (r.returncode, r.stdout, r.stderr))
finally:
    c.close()
print("failures: %d" % fails)
sys.exit(1 if fails else 0)
PY
