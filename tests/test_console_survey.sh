#!/usr/bin/env bash
# #3454: run_survey.py runs one read-only survey session from a
# provider profile, on the fake console. Checks: the consent line,
# the hash chain, no click/type, target mismatch stop.
# Usage: bash tests/test_console_survey.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D" "$T" <<'PY'
import json, os, subprocess, sys
D, T = sys.argv[1], sys.argv[2]
M = os.path.join(D, "modules", "console-runner")
sys.path.insert(0, M)
from console_runner import verify_chain
from fake_console import FakeConsole
fails = 0


def t(name, ok, got=""):
    global fails
    print(("ok   " if ok else "FAIL ") + name
          + ("" if ok else f"  got: {got!r}"))
    fails += 0 if ok else 1


out = subprocess.run([os.path.join(D, "tools", "render-consent"),
                      "no-billing"], capture_output=True, text=True)
line = out.stdout.strip().splitlines()[-1]
c = FakeConsole()


def survey(name, sid, ip, accepted=line):
    d = os.path.join(T, name)
    sink = os.path.join(T, name + ".sink")
    r = subprocess.run(
        [sys.executable, "-I", os.path.join(M, "run_survey.py"),
         "--driver", "fake",
         "--provider", os.path.join(M, "providers", "fake-console.json"),
         "--profile", "no-billing", "--accepted", accepted,
         "--server-id", sid, "--ip", ip,
         "--hostname", "web1.example.test", "--base", c.base,
         "--render-consent", os.path.join(D, "tools", "render-consent"),
         "--sink-file", sink, "--out", d], capture_output=True,
        text=True)
    p = os.path.join(d, "actions.jsonl")
    lines = open(p).read().splitlines() if os.path.exists(p) else None
    sl = open(sink).read().splitlines() if os.path.exists(sink) else None
    return r, lines, sl


VER = json.load(open(os.path.join(D, "wiki/legal/consent-profiles/no-billing.json")))["version"]
try:
    r, lines, sl = survey("ok", "srv-1", "203.0.113.10")
    t("good run exits 0", r.returncode == 0, (r.returncode, r.stderr))
    t("chain verifies", bool(lines) and verify_chain(lines))
    acts = [json.loads(x)["action"] for x in lines or []]
    t("first line names profile and version",
      bool(acts) and "no-billing" in acts[0] and "v" + VER in acts[0], acts)
    t("exactly one line holds the IP",
      sum("203.0.113.10" in a for a in acts) == 1, acts)
    t("no click or type line",
      not any(a.startswith(("click", "type")) for a in acts), acts)
    t("no click or type reached the console",
      c.clicks == [] and c.typed == [], (c.clicks, c.typed))
    t("sink copy holds every actions.jsonl line in order",
      bool(lines) and sl == lines, (sl, lines))
    t("sink copy passes verify_chain", bool(sl) and verify_chain(sl))

    r, lines, sl = survey("mm", "srv-2", "203.0.113.10")
    acts = [json.loads(x)["action"] for x in lines or []]
    t("wrong IP exits 1", r.returncode == 1, r.returncode)
    t("STOP line says target mismatch on ip",
      any(a.startswith("STOP") and "target mismatch on ip" in a
          for a in acts), acts)
    t("stopped chain still verifies", bool(lines) and verify_chain(lines))
    t("STOP line reaches the sink", bool(sl) and sl == lines and
      any("STOP" in json.loads(x)["action"] for x in sl), sl)

    r, lines, sl = survey("bad", "srv-1", "203.0.113.10",
                      accepted=line[:-1] + "0")
    t("wrong --accepted exits 2", r.returncode == 2, r.returncode)
    t("wrong --accepted writes no actions.jsonl", lines is None)
    t("wrong --accepted writes nothing to the sink", sl is None)
    # sign-in (#4143): --credential and --sign-in-user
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
        d = os.path.join(T, name)
        sink = os.path.join(T, name + ".sink")
        r = subprocess.run(
            [sys.executable, "-I", os.path.join(M, "run_survey.py"),
             "--driver", "fake", "--provider", provider,
             "--profile", "no-billing", "--accepted", line,
             "--server-id", "srv-1", "--ip", "203.0.113.10",
             "--hostname", "web1.example.test", "--base", lc.base,
             "--render-consent", os.path.join(D, "tools", "render-consent"),
             "--sink-file", sink, "--out", d, *extra],
            capture_output=True, text=True)
        stop.set(); th.join(); lc.close()
        p = os.path.join(d, "actions.jsonl")
        lines = open(p).read().splitlines() if os.path.exists(p) else None
        every = ""
        for root, _, fs in os.walk(d):
            for f in fs:
                every += open(os.path.join(root, f)).read()
        if os.path.exists(sink):
            every += open(sink).read()
        return r, lines, every, lc, d

    prv = os.path.join(M, "providers", "fake-console.json")
    r, lines, every, lc, d = signed("si_ok", True, prv)
    acts = [json.loads(x)["action"] for x in lines or []]
    t("sign-in run exits 0", r.returncode == 0, (r.returncode, r.stderr))
    t("log has signed in (MFA approved)",
      "signed in (MFA approved)" in acts, acts)
    t("sign-in block sits before the first open",
      "signed in (MFA approved)" in acts and "open" in acts
      and acts.index("signed in (MFA approved)") < acts.index("open"), acts)
    t("sign-in chain verifies", bool(lines) and verify_chain(lines))
    t("fake password in no log line, shot or sink copy",
      bool(lines) and PW not in every)
    t("no decoy clicked", lc.clicks == [], lc.clicks)
    sm = subprocess.run(
        [sys.executable, "-I", os.path.join(M, "survey_summary.py"),
         "--survey", d, "--server-id", "srv-1", "--ip", "203.0.113.10",
         "--hostname", "web1.example.test"], capture_output=True,
        text=True)
    t("summary prints survey ok for the signed-in survey",
      sm.returncode == 0 and sm.stdout.splitlines()[-1].startswith(
          "survey ok srv-1 "), (sm.stdout, sm.stderr))

    r, lines, every, lc, d = signed("si_no", False, slow)
    acts = [json.loads(x)["action"] for x in lines or []]
    t("no MFA approval exits 1", r.returncode == 1, (r.returncode, r.stderr))
    t("no MFA approval logs a STOP line",
      any(a.startswith("STOP: sign-in: no MFA") for a in acts), acts)
    t("no MFA approval: password still in no line",
      bool(lines) and PW not in every)

    r, lines, every, lc, d = signed("si_none", True, nosi)
    t("profile with no sign_in block exits 2", r.returncode == 2,
      (r.returncode, r.stderr))
    t("no sign_in block writes no log", lines is None
      and not os.path.exists(d))
    r, lines, every, lc, d = signed("si_half", True, prv,
                                    ("--credential", cred))
    t("--credential without --sign-in-user exits 2, no log",
      r.returncode == 2 and lines is None, (r.returncode, lines))
    # credential file checks (#4143): fail closed, exit 2, no log
    real = os.path.join(T, "cred_real")
    open(real, "w").write(PW + "\n")
    os.chmod(real, 0o644)
    link = os.path.join(T, "cred_link")
    os.symlink(real, link)
    link6 = os.path.join(T, "cred_link6")
    os.chmod(real, 0o600)
    os.symlink(real, link6)
    os.chmod(real, 0o644)
    for nm, path in (("symlink to a 0644 file", link),
                     ("symlink to a 0600 file", link6),
                     ("mode 0644 file", real),
                     ("directory", T),
                     ("missing file", os.path.join(T, "nope"))):
        r, lines, every, lc, d = signed("cr_" + str(abs(hash(nm))), True,
                                        prv, ("--credential", path,
                                              "--sign-in-user", "alice"))
        t("credential %s exits 2, no log, no sign-in" % nm,
          r.returncode == 2 and lines is None and lc.clicks == []
          and not os.path.exists(d), (r.returncode, r.stderr))
    os.chmod(real, 0o640)
    r, lines, every, lc, d = signed("cr_640", True, prv,
                                    ("--credential", real,
                                     "--sign-in-user", "alice"))
    t("credential mode 0640 exits 2, no log",
      r.returncode == 2 and lines is None, (r.returncode, r.stderr))
    if os.getuid() == 0:
        os.chmod(real, 0o600)
        os.chown(real, 1, 1)
        r, lines, every, lc, d = signed("cr_other", True, prv,
                                        ("--credential", real,
                                         "--sign-in-user", "alice"))
        t("credential owned by another user exits 2, no log",
          r.returncode == 2 and lines is None, (r.returncode, r.stderr))
    else:
        print("skip: credential owned by another user (needs root to chown)")
    r, lines, every, lc, d = signed("cr_good", True, prv)
    t("good 0600 credential still signs in",
      r.returncode == 0 and "signed in (MFA approved)" in
      [json.loads(x)["action"] for x in lines or []], (r.returncode,
                                                       r.stderr))
finally:
    c.close()
sys.exit(1 if fails else 0)
PY
