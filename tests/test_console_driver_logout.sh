#!/usr/bin/env bash
# #3983: a real (playwright) survey or change run hands the provider
# profile's logout_url to the driver, so the log ends in "session closed".
# A stub pw_driver records the kwargs; no browser is started.
# Usage: bash tests/test_console_driver_logout.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D" "$T" <<'PY'
import json, os, subprocess, sys, types
D, T = sys.argv[1], sys.argv[2]
M = os.path.join(D, "modules", "console-runner")
sys.path.insert(0, M)
from fake_console import FakeConsole, FakeDriver
import run_survey, run_change
fails = 0
CALLS = []


def t(name, ok, got=""):
    global fails
    print(("ok   " if ok else "FAIL ") + name
          + ("" if ok else f"  got: {got!r}"))
    fails += 0 if ok else 1


class Stub:
    """Stands in for PlaywrightDriver over the fake console; like the
    real one it has end_session and session_open only with a logout_url."""
    def __init__(self, net_allow, target_keys=(), logout_url=None):
        CALLS.append({"logout_url": logout_url, "net_allow": net_allow,
                      "target_keys": target_keys})
        self.logout_url = logout_url
        self._d = FakeDriver(CALLS_BASE[0])

    def __getattr__(self, name):
        if name in ("end_session", "session_open") and not self.logout_url:
            raise AttributeError(name)
        return getattr(self._d, name)


CALLS_BASE = [None]
mod = types.ModuleType("pw_driver")
mod.PlaywrightDriver = Stub
sys.modules["pw_driver"] = mod

c = FakeConsole()
CALLS_BASE[0] = c.base
RC = os.path.join(D, "tools", "render-consent")
consent = subprocess.run([RC, "no-billing"], capture_output=True,
                         text=True).stdout.strip().splitlines()[-1]
prov = json.load(open(os.path.join(M, "providers", "fake-console.json")))
LOGOUT = "{base}/logout"
KEY = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIexampleexampleexampleexample t@example"
kf = os.path.join(T, "key.pub")
open(kf, "w").write(KEY + "\n")


def provfile(name, with_logout):
    p = dict(prov)
    p.pop("logout_url", None)
    if with_logout:
        p["logout_url"] = LOGOUT
        # the checker needs logout_url to match a net_allow entry
        p["net_allow"] = list(p["net_allow"]) + [LOGOUT]
    path = os.path.join(T, name + ".json")
    json.dump(p, open(path, "w"))
    return path


def last(out):
    return json.loads(open(os.path.join(out, "actions.jsonl"))
                      .read().splitlines()[-1])["action"]


def survey(name, pf):
    out = os.path.join(T, name)
    rc = run_survey.main(["--driver", "playwright", "--provider", pf,
                          "--profile", "no-billing", "--accepted", consent,
                          "--server-id", "srv-1", "--ip", "203.0.113.10",
                          "--hostname", "web1.example.test", "--base", c.base,
                          "--render-consent", RC, "--out", out,
                          "--sink-file", os.path.join(T, name + ".sink")])
    return rc, out


def change(name, pf, sd):
    out = os.path.join(T, name)
    want = run_change.change_line("srv-1", KEY)
    h = json.loads(open(os.path.join(sd, "actions.jsonl"))
                   .read().splitlines()[-1])["hash"]
    rc = run_change.main(["--driver", "playwright", "--provider", pf,
                          "--server-id", "srv-1", "--ip", "203.0.113.10",
                          "--hostname", "web1.example.test", "--base", c.base,
                          "--pubkey-file", kf, "--survey", sd,
                          "--survey-ok", "survey ok srv-1 " + h[:12],
                          "--approved", want, "--out", out,
                          "--sink-file", os.path.join(T, name + ".sink")])
    return rc, out


want_url = c.base + "/logout"
for label, wl in (("with logout_url", True), ("without logout_url", False)):
    pf = provfile("p%d" % wl, wl)
    CALLS.clear()
    rc, so = survey("s%d" % wl, pf)
    exp = want_url if wl else None
    t("survey %s: driver gets %r" % (label, exp),
      len(CALLS) == 1 and CALLS[0]["logout_url"] == exp, CALLS)
    t("survey %s: log ends %s" % (label, "session closed" if wl else
      "session check skipped"), rc == 0 and last(so).startswith(
          "session closed" if wl else "session check skipped"), (rc, last(so)))
    CALLS.clear()
    rc, co = change("c%d" % wl, pf, so)
    t("change %s: driver gets %r" % (label, exp),
      len(CALLS) == 1 and CALLS[0]["logout_url"] == exp, CALLS)
    t("change %s: log ends %s" % (label, "session closed" if wl else
      "session check skipped"), rc == 0 and last(co).startswith(
          "session closed" if wl else "session check skipped"), (rc, last(co)))
t("fake driver still built", type(run_survey.make_driver(
    "fake", c.base, prov)).__name__ == "FakeDriver")
c.close() if hasattr(c, "close") else None
sys.exit(1 if fails else 0)
PY
