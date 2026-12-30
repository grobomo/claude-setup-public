#!/usr/bin/env bash
# #3480: run_change.py adds an SSH key on the fake console only after a
# confirmed survey and one approved line. Runs run_survey.py first.
# Usage: bash tests/test_console_change.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D" "$T" <<'PY'
import json, os, subprocess, sys
D, T = sys.argv[1], sys.argv[2]
M = os.path.join(D, "modules", "console-runner")
sys.path.insert(0, M)
from console_runner import AuditLog, verify_chain
from fake_console import FakeConsole
fails = 0
KEY = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIexampleexampleexampleexample test@example"
kf = os.path.join(T, "key.pub")
open(kf, "w").write(KEY + "\n")


def t(name, ok, got=""):
    global fails
    print(("ok   " if ok else "FAIL ") + name
          + ("" if ok else f"  got: {got!r}"))
    fails += 0 if ok else 1


RC = os.path.join(D, "tools", "render-consent")
consent = subprocess.run([RC, "no-billing"], capture_output=True,
                         text=True).stdout.strip().splitlines()[-1]
c = FakeConsole()
HOST = "web1.example.test"


def survey(name, sid="srv-1", ip="203.0.113.10", host=HOST):
    d = os.path.join(T, name)
    r = subprocess.run(
        [sys.executable, "-I", os.path.join(M, "run_survey.py"),
         "--driver", "fake", "--provider",
         os.path.join(M, "providers", "fake-console.json"),
         "--profile", "no-billing", "--accepted", consent,
         "--server-id", sid, "--ip", ip, "--hostname", host,
         "--base", c.base, "--render-consent", RC,
         "--sink-file", os.path.join(T, name + ".sink"), "--out", d],
        capture_output=True, text=True)
    assert r.returncode == 0, r.stderr
    return d


def last_hash(d):
    return json.loads(open(os.path.join(d, "actions.jsonl"))
                      .read().splitlines()[-1])["hash"]


def py(*args):
    return subprocess.run([sys.executable, "-I",
                           os.path.join(M, "run_change.py")] + list(args),
                          capture_output=True, text=True)


def change(name, sd, sid="srv-1", ip="203.0.113.10", ok=None,
           approved=None, host=HOST):
    out = os.path.join(T, name)
    want = py("--print-line", "--server-id", sid,
              "--pubkey-file", kf).stdout.strip()
    ok = ok if ok is not None else "survey ok %s %s" % (
        sid, last_hash(sd)[:12])
    r = py("--driver", "fake", "--provider",
           os.path.join(M, "providers", "fake-console.json"),
           "--server-id", sid, "--ip", ip, "--hostname", host,
           "--base", c.base, "--pubkey-file", kf, "--survey", sd,
           "--survey-ok", ok, "--approved", approved or want,
           "--sink-file", os.path.join(T, name + ".sink"), "--out", out)
    p = os.path.join(out, "actions.jsonl")
    lines = open(p).read().splitlines() if os.path.exists(p) else None
    return r, lines


def clean():
    return c.clicks == [] and c.typed == []


try:
    sd = survey("s1")
    t("survey click-free before change", clean(), (c.clicks, c.typed))
    pl = py("--print-line", "--server-id", "srv-1", "--pubkey-file", kf)
    t("print-line prints one change line",
      pl.returncode == 0 and pl.stdout.startswith(
          "change add-ssh-key srv-1 "), pl.stdout)

    # refusals first: nothing may happen
    bad = [("wrong survey-ok", dict(ok="survey ok srv-1 000000000000")),
           ("survey-ok for another server",
            dict(ok="survey ok srv-2 %s" % last_hash(sd)[:12])),
           ("different approved line",
            dict(approved="change add-ssh-key srv-1 000000000000")),
           ("approved line for another server",
            dict(approved=pl.stdout.strip().replace("srv-1", "srv-2")))]
    for n, kw in bad:
        r, lines = change("b" + n[:3] + str(len(n)), sd, **kw)
        t(n + " exits 2", r.returncode == 2, (r.returncode, r.stderr))
        t(n + ": no click, no text, no actions.jsonl",
          clean() and lines is None, (c.clicks, c.typed, lines))
    sd2 = survey("s2", sid="srv-2", ip="203.0.113.20",
                host="web2.example.test")  # other target
    r, lines = change("other", sd2)  # --server-id srv-1, survey of srv-2
    t("survey dir naming another server exits 2",
      r.returncode == 2, (r.returncode, r.stderr))
    t("survey of another server: nothing happened",
      clean() and lines is None, (c.clicks, c.typed, lines))

    # forged survey: edited line breaks the chain
    fd = os.path.join(T, "forged")
    os.makedirs(fd)
    src = open(os.path.join(sd, "actions.jsonl")).read()
    open(os.path.join(fd, "actions.jsonl"), "w").write(
        src.replace("survey done", "survey dune"))
    r, lines = change("forg", fd)
    t("tampered survey exits 2, nothing happens",
      r.returncode == 2 and clean() and lines is None,
      (r.returncode, c.clicks, c.typed))

    r, lines = change("good", sd)
    t("good run exits 0", r.returncode == 0, (r.returncode, r.stderr))
    t("one Add SSH key click on srv-1",
      c.clicks == ["/servers/srv-1/do/Add SSH key"], c.clicks)
    t("key text typed once", c.typed == [KEY], c.typed)
    t("new chain verifies", bool(lines) and verify_chain(lines))
    acts = [json.loads(x)["action"] for x in lines or []]
    t("log ends with change done then session closed",
      acts[-2:] == ["change done", "session closed"], acts)
    t("sink copy equals log",
      open(os.path.join(T, "good.sink")).read().splitlines() == lines)

    # a console that keeps the old session after logout (#3805)
    c.keep_open_after_stop = True
    r, lines = change("keep", sd)
    acts = [json.loads(x)["action"] for x in lines or []]
    t("session kept open: exit 2", r.returncode == 2,
      (r.returncode, r.stderr))
    t("session kept open: log ends change done, session still open",
      acts[-2:] == ["change done", "session still open"], acts)
    t("session kept open: STOP on stderr", "still open" in r.stderr,
      r.stderr)
    t("session kept open: chain verifies", bool(lines)
      and verify_chain(lines))
    c.keep_open_after_stop = False

    # target mismatch during the change (survey log says .99, page .10)
    c.clicks.clear(); c.typed.clear()
    md = os.path.join(T, "forgedok")
    lg = AuditLog(md, lambda l: None)
    lg.add("", "survey start: profile no-billing v0.1", "survey")
    lg.add("", "target srv-1 203.0.113.99 " + HOST, "survey")
    lg.add("", "survey done", "survey")
    r, lines = change("mm", md, ip="203.0.113.99")
    acts = [json.loads(x)["action"] for x in lines or []]
    t("target mismatch exits 1", r.returncode == 1,
      (r.returncode, r.stderr))
    t("STOP line says target mismatch",
      any(a.startswith("STOP") and "target mismatch" in a
          for a in acts), acts)
    t("mismatch: no click, no text", clean(), (c.clicks, c.typed))
    t("stopped chain verifies", bool(lines) and verify_chain(lines))
    # sign-in (#4196): --credential and --sign-in-user, as in the survey
    import threading, time
    PW = "Fake-Sign1n-pw-91"
    prov = json.load(open(os.path.join(M, "providers", "fake-console.json")))
    slow = os.path.join(T, "slow.json")
    prov["sign_in"]["mfa_wait_s"] = 1
    json.dump(prov, open(slow, "w"))
    nosi = os.path.join(T, "nosi.json")
    del prov["sign_in"]
    json.dump(prov, open(nosi, "w"))
    cred = os.path.join(T, "cred")
    open(cred, "w").write(PW + "\n")
    os.chmod(cred, 0o600)
    prv = os.path.join(M, "providers", "fake-console.json")
    sd3 = survey("s3")

    def signed(name, approve, provider, extra=("--credential", cred,
                                               "--sign-in-user", "alice")):
        # any stop deletes the credential file (phase 4): one per run
        if not os.path.exists(cred):
            open(cred, "w").write(PW + "\n")
            os.chmod(cred, 0o600)
        lc = FakeConsole(password=PW, require_login=True)
        stop = threading.Event()

        def appr():
            while not stop.is_set():
                if approve:
                    lc.approve_mfa()
                time.sleep(0.1)
        th = threading.Thread(target=appr, daemon=True)
        th.start()
        out = os.path.join(T, name)
        sink = os.path.join(T, name + ".sink")
        want = py("--print-line", "--server-id", "srv-1",
                  "--pubkey-file", kf).stdout.strip()
        r = py("--driver", "fake", "--provider", provider,
               "--server-id", "srv-1", "--ip", "203.0.113.10",
               "--hostname", HOST, "--base", lc.base, "--pubkey-file", kf,
               "--survey", sd3, "--survey-ok",
               "survey ok srv-1 " + last_hash(sd3)[:12],
               "--approved", want, "--sink-file", sink, "--out", out,
               *extra)
        stop.set(); th.join(); lc.close()
        p = os.path.join(out, "actions.jsonl")
        lines = open(p).read().splitlines() if os.path.exists(p) else None
        every = ""
        for root, _, fs in os.walk(out):
            for f in fs:
                every += open(os.path.join(root, f)).read()
        if os.path.exists(sink):
            every += open(sink).read()
        return r, lines, every, lc, out

    r, lines, every, lc, out = signed("si_ok", True, prv)
    acts = [json.loads(x)["action"] for x in lines or []]
    t("signed-in change exits 0", r.returncode == 0, (r.returncode, r.stderr))
    t("sign-in block sits before the Add SSH key click",
      "signed in (MFA approved)" in acts and "click Add SSH key" in acts
      and acts.index("signed in (MFA approved)")
      < acts.index("click Add SSH key"), acts)
    t("signed-in log ends change done then session closed",
      acts[-2:] == ["change done", "session closed"], acts)
    t("signed-in chain verifies", bool(lines) and verify_chain(lines))
    t("signed-in: key typed once, one click",
      lc.typed == ["alice", PW, KEY] and lc.clicks == ["/servers/srv-1/do/Add SSH key"],
      (lc.typed, lc.clicks))
    t("fake password in no log line, shot or sink line",
      bool(lines) and PW not in every)
    sm = subprocess.run(
        [sys.executable, "-I", os.path.join(M, "change_summary.py"),
         "--change", out, "--server-id", "srv-1", "--ip", "203.0.113.10",
         "--hostname", HOST], capture_output=True, text=True)
    t("summary prints change done for the signed-in change",
      sm.returncode == 0 and sm.stdout.splitlines()[-1].startswith(
          "change done srv-1 "), (sm.stdout, sm.stderr))
    ck = subprocess.run(
        [sys.executable, "-I", os.path.join(M, "check_run_done.py"),
         "--survey", sd3, "--change", out,
         "--recap", os.path.join(T, "none"),
         "--credential", os.path.join(T, "none"),
         "--received", os.path.join(T, "none")],
        capture_output=True, text=True)
    t("check_run_done prints ok change for the signed-in change",
      any(x.startswith("ok change:") for x in ck.stdout.splitlines()),
      ck.stdout)

    r, lines, every, lc, out = signed("si_no", False, slow)
    acts = [json.loads(x)["action"] for x in lines or []]
    t("no MFA approval exits 1", r.returncode == 1, (r.returncode, r.stderr))
    t("no MFA approval logs a STOP line, no click",
      any(a.startswith("STOP: sign-in: no MFA") for a in acts)
      and lc.clicks == [] and KEY not in lc.typed, (acts, lc.clicks))
    t("no MFA approval: password in no line", bool(lines) and PW not in every)

    r, lines, every, lc, out = signed("si_none", True, nosi)
    t("provider with no sign_in block exits 2, no log",
      r.returncode == 2 and lines is None and not os.path.exists(out),
      (r.returncode, r.stderr))
    r, lines, every, lc, out = signed("si_half", True, prv,
                                      ("--credential", cred))
    t("--credential alone exits 2, no log",
      r.returncode == 2 and lines is None and lc.clicks == [],
      (r.returncode, lines))
    r, lines, every, lc, out = signed("si_half2", True, prv,
                                      ("--sign-in-user", "alice"))
    t("--sign-in-user alone exits 2, no log",
      r.returncode == 2 and lines is None, (r.returncode, lines))
    os.chmod(cred, 0o644)
    r, lines, every, lc, out = signed("si_644", True, prv)
    t("credential mode 0644 exits 2, no log, nothing clicked",
      r.returncode == 2 and lines is None and lc.clicks == []
      and lc.typed == [], (r.returncode, r.stderr))
    os.chmod(cred, 0o600)
finally:
    c.close()
sys.exit(1 if fails else 0)
PY
