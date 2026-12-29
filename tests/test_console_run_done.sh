#!/usr/bin/env bash
# #3832: check_run_done.py checks each exit part of an assisted run
# (phase 2.4 of #1199): survey, change, recap, credential, log copy.
# Usage: bash tests/test_console_run_done.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D" "$T" <<'PY'
import json, os, shutil, subprocess, sys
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


def run(*args):
    return subprocess.run([sys.executable, "-I", os.path.join(M, *args[:1])]
                          + list(args[1:]), capture_output=True, text=True)


RC = os.path.join(D, "tools", "render-consent")
consent = subprocess.run([RC, "no-billing"], capture_output=True,
                         text=True).stdout.strip().splitlines()[-1]
prov = os.path.join(M, "providers", "fake-console.json")
c = FakeConsole()
try:
    kf = os.path.join(T, "key.pub")
    KEY = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIexampleexampleexampleexample t@example"
    open(kf, "w").write(KEY + "\n")
    common = ["--driver", "fake", "--provider", prov, "--server-id", "srv-1",
              "--ip", "203.0.113.10", "--hostname", "web1.example.test",
              "--base", c.base]
    sd, cd = os.path.join(T, "survey"), os.path.join(T, "change")
    r = run("run_survey.py", *common, "--profile", "no-billing",
            "--accepted", consent, "--render-consent", RC,
            "--sink-file", os.path.join(T, "s.sink"), "--out", sd)
    assert r.returncode == 0, r.stderr
    last = json.loads(open(os.path.join(sd, "actions.jsonl"))
                      .read().splitlines()[-1])["hash"]
    want = run("run_change.py", "--print-line", "--server-id", "srv-1",
               "--pubkey-file", kf).stdout.strip()
    r = run("run_change.py", *common, "--pubkey-file", kf, "--survey", sd,
            "--survey-ok", "survey ok srv-1 " + last[:12], "--approved", want,
            "--sink-file", os.path.join(T, "c.sink"), "--out", cd)
    assert r.returncode == 0, r.stderr

    def lines(d):
        return open(os.path.join(d, "actions.jsonl")).read().splitlines()

    def syslog(path, ls):
        with open(path, "w") as f:
            for i, ln in enumerate(ls):
                f.write("Dec 27 10:00:%02d host console-runner: %s\n"
                        % (i % 60, ln))
        return path

    good_recap = os.path.join(T, "recap")
    open(good_recap, "w").write(
        "PLAY RECAP ****\nweb1 : ok=5 changed=2 unreachable=0 failed=0 "
        "skipped=0 rescued=0 ignored=0\nweb2 : ok=5 changed=0 "
        "unreachable=0 failed=0 skipped=0\n")
    good_copy = syslog(os.path.join(T, "copy"), lines(sd) + lines(cd))
    gone = os.path.join(T, "no-such-credential")

    def chk(survey=sd, change=cd, recap=good_recap, cred=gone,
            copy=good_copy):
        r = run("check_run_done.py", "--survey", survey, "--change", change,
                "--recap", recap, "--credential", cred, "--received", copy)
        return r.returncode, r.stdout.strip().splitlines()

    rc, out = chk()
    t("all good exits 0", rc == 0, (rc, out))
    for part in ("survey", "change", "recap", "credential", "log copy"):
        t("one ok line for " + part,
          sum(1 for x in out if x.startswith("ok " + part + ":")) == 1, out)
    t("no FAIL line when good", not any(x.startswith("FAIL") for x in out), out)

    def broken(name, part, **kw):
        rc, out = chk(**kw)
        fl = [x for x in out if x.startswith("FAIL")]
        t(name + " exits 1 and names " + part,
          rc == 1 and len(fl) == 1 and fl[0].startswith("FAIL " + part + ":"),
          (rc, out))

    # cut survey chain: drop the middle line
    cut = os.path.join(T, "cut")
    os.makedirs(cut)
    ls = lines(sd)
    open(os.path.join(cut, "actions.jsonl"), "w").write(
        "\n".join(ls[:1] + ls[2:]) + "\n")
    broken("cut survey chain", "survey", survey=cut,
           copy=syslog(os.path.join(T, "c1"), ls[:1] + ls[2:] + lines(cd)))
    # change log without change done
    nd = os.path.join(T, "nodone")
    os.makedirs(nd)
    lc = lines(cd)
    open(os.path.join(nd, "actions.jsonl"), "w").write(
        "\n".join(lc[:-2]) + "\n")
    broken("change log without change done", "change", change=nd,
           copy=syslog(os.path.join(T, "c2"), lines(sd) + lc[:-2]))
    # recap host failed=1
    bad = os.path.join(T, "badrecap")
    open(bad, "w").write(open(good_recap).read().replace(
        "web2 : ok=5 changed=0 unreachable=0 failed=0",
        "web2 : ok=4 changed=0 unreachable=0 failed=1"))
    broken("recap host with failed=1", "recap", recap=bad)
    emp = os.path.join(T, "emptyrecap")
    open(emp, "w").write("nothing here\n")
    broken("recap with no host", "recap", recap=emp)
    # credential still there
    cf = os.path.join(T, "cred")
    open(cf, "w").write("x")
    broken("credential file present", "credential", cred=cf)
    # received copy differs: one edited line, and a dropped last line
    ed = lines(cd)
    ed[1] = ed[1].replace("srv-1", "srv-9")
    broken("received copy with an edited line", "log copy",
           copy=syslog(os.path.join(T, "c3"), lines(sd) + ed))
    broken("received copy missing the change log", "log copy",
           copy=syslog(os.path.join(T, "c4"), lines(sd)))
    broken("received file missing", "log copy",
           copy=os.path.join(T, "nofile"))

    # change made from a second survey of the same target (other hash)
    def survey_of(sid, out, ip="203.0.113.10", host="web1.example.test"):
        a = ["--driver", "fake", "--provider", prov, "--server-id", sid,
             "--ip", ip, "--hostname", host,
             "--base", c.base]
        r = run("run_survey.py", *a, "--profile", "no-billing",
                "--accepted", consent, "--render-consent", RC,
                "--sink-file", out + ".sink", "--out", out)
        assert r.returncode == 0, r.stderr
        return a

    sd2 = os.path.join(T, "survey2")
    survey_of("srv-1", sd2)
    broken("change made from another survey of the same target", "change",
           survey=sd2, copy=syslog(os.path.join(T, "c5"),
                                   lines(sd2) + lines(cd)))
    # change made from a survey of another server id
    sd3, cd3 = os.path.join(T, "survey3"), os.path.join(T, "change3")
    a3 = survey_of("srv-2", sd3, "203.0.113.20", "web2.example.test")
    last3 = json.loads(lines(sd3)[-1])["hash"]
    want3 = run("run_change.py", "--print-line", "--server-id", "srv-2",
                "--pubkey-file", kf).stdout.strip()
    r = run("run_change.py", *a3, "--pubkey-file", kf, "--survey", sd3,
            "--survey-ok", "survey ok srv-2 " + last3[:12],
            "--approved", want3, "--sink-file", os.path.join(T, "c3.sink"),
            "--out", cd3)
    assert r.returncode == 0, r.stderr
    broken("change made from a survey of another server id", "change",
           change=cd3, copy=syslog(os.path.join(T, "c6"),
                                   lines(sd) + lines(cd3)))
    # #3984: both logs must end "... done" then "session closed"
    import hashlib

    def tail_line(ls, action):
        last = json.loads(ls[-1])
        rec = {"seq": last["seq"] + 1, "ts": last["ts"], "url": last["url"],
               "action": action, "approval": last["approval"],
               "shot": last["shot"], "prev": last["hash"]}
        # the hash covers every field but itself (verify_chain's rule)
        rec["hash"] = hashlib.sha256(
            json.dumps(rec, sort_keys=True).encode()).hexdigest()
        return json.dumps(rec, sort_keys=True)

    def mklog(name, ls):
        d = os.path.join(T, name)
        os.makedirs(d)
        open(os.path.join(d, "actions.jsonl"), "w").write("\n".join(ls) + "\n")
        return d

    ls_s, ls_c = lines(sd), lines(cd)
    assert json.loads(ls_s[-1])["action"] == "session closed"
    assert json.loads(ls_c[-1])["action"] == "session closed"
    d = mklog("s-nolast", ls_s[:-1])
    broken("survey log ending in survey done", "survey", survey=d,
           copy=syslog(os.path.join(T, "c7"), ls_s[:-1] + ls_c))
    d = mklog("c-nolast", ls_c[:-1])
    broken("change log ending in change done", "change", change=d,
           copy=syslog(os.path.join(T, "c8"), ls_s + ls_c[:-1]))
    for nm, act in (("skipped", "session check skipped: driver cannot check"),
                    ("open", "session still open")):
        alt = ls_c[:-1] + [tail_line(ls_c[:-1], act)]
        d = mklog("c-" + nm, alt)
        broken("change log ending in session " + nm, "change", change=d,
               copy=syslog(os.path.join(T, "c9" + nm), ls_s + alt))
finally:
    c.close()
sys.exit(1 if fails else 0)
PY
