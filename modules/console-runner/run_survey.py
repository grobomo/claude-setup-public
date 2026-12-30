#!/usr/bin/env python3
"""Run ONE read-only survey session (#3454, pin of #1199).

  run_survey.py --driver fake|playwright --provider FILE --profile NAME
      --accepted LINE --server-id ID --ip IP --hostname HOST
      --base URL --out DIR

Reads the provider profile (providers/*.json: page patterns, deny
labels, network allow-list; {base}, {server_id} are filled in), checks
that --accepted is exactly the line `tools/render-consent NAME` prints,
opens the one server page through Runner (target lock, URL lock) and
logs it; each audit line also goes to the syslog sink (log_sender.py).
It never clicks or types: a survey only reads, with one exception
(#4143): with --credential PATH and --sign-in-user NAME it first signs
in through sign_in.py (the profile's sign_in block; a profile without
one exits 2 before any log line). The driver opens the sign-in page
itself, not through Runner.open (that runs the target lock first), and
sign_in runs with that page as the only page pattern. The log then
holds, after the target line, two "type into" lines, one "click" line
and "signed in (MFA approved)", all with approval sign-in, before the
first open; survey_summary.py accepts exactly that block. Without
--credential the run never clicks or types. No MFA approval in time
stops the run (exit 1).
Log (OUT/actions.jsonl): line 1 names the profile and version, line 2
the target, then the page open, then "survey done".
After "survey done" the runner stops, logs out and asks for the page
again with the old session: "session closed" is the last line; if the
console still answers, "session still open" is the last line (#3654).
Exit: 0 survey done, 1 the runner stopped (a STOP line is logged),
2 bad usage or wrong --accepted (nothing is written then), or the
old session is still open after stop. SIGTERM or SIGINT (#3749): a
"STOP: stopped by user" line, then "session closed", exit 1.
"""
import argparse
import importlib.machinery
import importlib.util
import json
import os
import re
import stat
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from console_runner import (AuditLog, Credential, Runner,  # noqa: E402
                            Signalled, Stop)
from log_sender import SyslogSink  # noqa: E402
from sign_in import sign_in  # noqa: E402

CRED_TTL_S = 3600  # time box of the credential file for one survey

# Installed copy: render-consent sits in tools/ next to this file.
CONSENT = os.path.join(HERE, "tools", "render-consent")
if not os.path.exists(CONSENT):  # repo checkout
    CONSENT = os.path.join(HERE, "..", "..", "tools", "render-consent")

# Installed copy: check-console-provider sits in tools/ too (#3845).
CHECKER = os.path.join(HERE, "tools", "check-console-provider")
if not os.path.exists(CHECKER):  # repo checkout
    CHECKER = os.path.join(HERE, "..", "..", "tools",
                           "check-console-provider")


def provider_problem(path):
    """None if tools/check-console-provider accepts the profile, else
    the line it prints (or why it could not run). Refuse on any doubt."""
    try:
        r = subprocess.run([sys.executable, "-I", CHECKER, path],
                           capture_output=True, text=True, timeout=30)
    except (OSError, subprocess.SubprocessError) as e:
        return "check-console-provider did not run: %s" % e
    if r.returncode == 0:
        return None
    return r.stdout.strip() or "check-console-provider failed"


def load_consent(path):
    loader = importlib.machinery.SourceFileLoader("render_consent", path)
    spec = importlib.util.spec_from_loader("render_consent", loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


def expected_line(path, profile):
    rc = load_consent(path)
    p, text = rc.render(profile)
    return p, rc.acceptance(p, rc.digest(text))


def fill(obj, vals):
    if isinstance(obj, dict):
        return {k: fill(v, vals) for k, v in obj.items()}
    if isinstance(obj, list):
        return [fill(x, vals) for x in obj]
    return obj.format(**vals) if isinstance(obj, str) else obj


def fill_provider(prov, vals):
    """Fill a provider file. The URL patterns get re.escape'd values
    (a base like 127.0.0.1 has dots; an id could hold regex text, #3671);
    every other field gets the plain values."""
    esc = {k: re.escape(v) for k, v in vals.items()}
    out = fill(prov, vals)
    for key in ("allow_pages", "net_allow"):
        if key in prov:
            out[key] = fill(prov[key], esc)
    return out


def make_sink(path):
    """Every audit line goes to syslog (tag console-runner, #1295);
    --sink-file swaps in a file so a test can read the copy."""
    if not path:
        return SyslogSink()

    def write(line):
        with open(path, "a", encoding="utf-8") as f:
            f.write(line + "\n")
    return SyslogSink(write)


def make_driver(kind, base, prov):
    """The one place a driver is built (#3983). Playwright gets the
    profile's logout_url, so a real run logs out and its log ends in
    "session closed"; without one the run says "session check skipped"."""
    if kind == "fake":
        from fake_console import FakeDriver
        return FakeDriver(base)
    from pw_driver import PlaywrightDriver
    return PlaywrightDriver(prov["net_allow"], prov["target_keys"],
                            logout_url=prov.get("logout_url"))


def sign_in_first(run, prov, user):
    """Open the profile's sign-in page on the driver (not through
    Runner.open: that locks on the target, a sign-in page shows none)
    and sign in; the escaped page is the only page pattern (#4143)."""
    spec = prov["sign_in"]
    run.driver.open(spec["page"])
    sign_in(run, spec, user, [re.escape(spec["page"])], prov["server_url"])


def credential_refusal(path):
    """Fail closed (#4143): why the credential file is not usable, or "".
    It must be a regular file (no symlink) owned by us, mode 0600 or
    stricter. lstat, so a link is judged as a link."""
    try:
        st = os.lstat(path)
    except OSError:
        return "missing or unreadable"
    if stat.S_ISLNK(st.st_mode):
        return "is a symlink"
    if not stat.S_ISREG(st.st_mode):
        return "not a regular file"
    if st.st_mode & 0o077:
        return "group or other can access it (needs 0600)"
    if st.st_uid != os.getuid():
        return "owned by another user"
    return ""


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    for a in ("driver", "provider", "profile", "accepted", "server-id",
              "ip", "hostname", "base", "out"):
        ap.add_argument("--" + a, required=True)
    ap.add_argument("--credential", default=None,
                    help="file holding the sign-in password (0600)")
    ap.add_argument("--sign-in-user", default=None,
                    help="user name to sign in with (needs --credential)")
    ap.add_argument("--render-consent", default=CONSENT)
    ap.add_argument("--sink-file", default=None,
                    help="test stand-in: append audit lines to FILE "
                    "instead of syslog")
    try:
        a = ap.parse_args(argv)
    except SystemExit:
        return 2
    if a.driver not in ("fake", "playwright"):
        print("bad --driver: " + a.driver, file=sys.stderr)
        return 2
    bad = provider_problem(a.provider)
    if bad:
        print(bad, file=sys.stderr)
        return 2
    try:
        prof, want = expected_line(a.render_consent, a.profile)
        with open(a.provider, encoding="utf-8") as f:
            prov = fill_provider(json.load(f),
                                 {"base": a.base.rstrip("/"),
                                  "server_id": a.server_id})
    except Exception as e:  # unreadable profile or provider: usage
        print("cannot load profile or provider: %s" % e, file=sys.stderr)
        return 2
    if a.accepted != want:
        print("--accepted is not the consent line for %s" % a.profile,
              file=sys.stderr)
        return 2
    if bool(a.credential) != bool(a.sign_in_user):
        print("--credential and --sign-in-user go together",
              file=sys.stderr)
        return 2
    if a.credential and not isinstance(prov.get("sign_in"), dict):
        print("no sign_in block in the profile", file=sys.stderr)
        return 2
    if a.credential:
        why = credential_refusal(a.credential)
        if why:
            print("credential file refused: %s" % why, file=sys.stderr)
            return 2
    target = {"server_id": a.server_id, "ip": a.ip, "hostname": a.hostname}
    driver = make_driver(a.driver, a.base, prov)
    log = AuditLog(a.out, make_sink(a.sink_file))
    cred = Credential(a.credential, CRED_TTL_S) if a.credential else None
    run = Runner(driver, log, target, prov["allow_pages"],
                 prov["deny_labels"], cred)
    log.add("", "survey start: profile %s v%s" % (prof["profile"],
                                                    prof["version"]),
            "survey")
    log.add("", "target %s %s %s" % (a.server_id, a.ip, a.hostname),
            "survey")
    rc = 0
    run.install_signal_stop()
    try:
        if cred:
            sign_in_first(run, prov, a.sign_in_user)
        run.open(prov["server_url"])
        run._note("survey done", "survey")
        run.stop("survey done")
        if run.close_session() is False:
            print("STOP: console session still open after stop for %s"
                  % a.server_id, file=sys.stderr)
            rc = 2
    except Stop as e:
        print("STOP: %s" % e, file=sys.stderr)
        rc = 1
    except Signalled:
        run.finish_signal()
        print("STOP: %s" % run.reason, file=sys.stderr)
        rc = 1
    finally:
        if hasattr(driver, "close"):
            driver.close()
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
