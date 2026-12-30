#!/usr/bin/env python3
"""Run ONE change session: add an SSH key (#3480, pin of #1199).

  run_change.py --print-line --server-id ID --pubkey-file FILE
  run_change.py --driver fake|playwright --provider FILE
      --server-id ID --ip IP --hostname HOST --base URL
      --pubkey-file FILE --survey DIR --survey-ok LINE
      --approved LINE --out DIR [--credential PATH --sign-in-user NAME]

--print-line prints the change line for that server and key:
`change add-ssh-key ID KEYHASH12` (KEYHASH12: first 12 hex chars of
the sha256 of the key text). The human approves exactly that line.
A change runs only when all of these hold (else exit 2, and nothing
is clicked, typed or written):
- --survey DIR holds a survey log (run_survey.py) whose chain
  verifies, whose target line names this server, IP and hostname, and
  whose last line is "survey done";
- --survey-ok is `survey ok ID HASH12`, HASH12 the first 12 chars of
  the last hash in that log: a person looked at this survey;
- --approved equals the change line above.
With --credential PATH and --sign-in-user NAME (both or neither, as in
run_survey.py, #4196) it first signs in through sign_in.py before the
server page: a provider file without a sign_in block, or a credential
file that run_survey.credential_refusal refuses, exits 2 before any log
line; no MFA approval in time is a STOP line (exit 1). The log then
holds the sign-in block (two "type into", one "click", "signed in (MFA
approved)", all approval sign-in) after the target line;
change_summary.py accepts exactly that block. Without --credential the
run and its log are as before.
Then it opens the server page (target lock, URL lock), clicks the
"Add SSH key" button and types the key; each step is a log line in
OUT/actions.jsonl (line 1 names the survey hash) and goes to the sink.
After "change done" it stops, logs out and asks for the page with the old
session, as run_survey.py does (#3805): the log then ends "session closed"
(exit 0) or "session still open" (exit 2).
Exit: 0 done, 1 the runner stopped (a STOP line is logged; SIGTERM or
SIGINT logs "STOP: stopped by user" then "session closed", #3749), 2
refused or the old session is still open.
"""
import argparse
import hashlib
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from console_runner import (AuditLog, Credential, Runner,  # noqa: E402
                            Signalled, Stop, verify_chain)
from run_survey import (CRED_TTL_S, credential_refusal, fill_provider,  # noqa: E402
                        make_driver, make_sink, provider_problem,
                        sign_in_first)


def change_line(server_id, key):
    h = hashlib.sha256(key.encode()).hexdigest()[:12]
    return "change add-ssh-key %s %s" % (server_id, h)


def check_survey(d, sid, ip, host):
    """Return the last hash of a good survey log, or raise ValueError."""
    with open(os.path.join(d, "actions.jsonl"), encoding="utf-8") as f:
        lines = f.read().splitlines()
    if len(lines) < 3 or not verify_chain(lines):
        raise ValueError("survey log is empty or its chain is broken")
    recs = [json.loads(x) for x in lines]
    want = "target %s %s %s" % (sid, ip, host)
    if recs[1]["action"] != want:
        raise ValueError("survey target line is not: " + want)
    acts = [r["action"] for r in recs]
    # "survey done", then (#3654) the session check line; "session
    # still open" is never accepted
    if not (acts[-1] == "survey done" or (
            len(acts) > 1 and acts[-2] == "survey done"
            and (acts[-1] == "session closed"
                 or acts[-1].startswith("session check skipped")))):
        raise ValueError("survey did not end in 'survey done'")
    return recs[-1]["hash"]


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--print-line", action="store_true")
    ap.add_argument("--server-id", required=True)
    ap.add_argument("--pubkey-file", required=True)
    for a in ("driver", "provider", "ip", "hostname", "base", "survey",
              "survey-ok", "approved", "out"):
        ap.add_argument("--" + a, default=None)
    ap.add_argument("--credential", default=None,
                    help="file holding the sign-in password (0600)")
    ap.add_argument("--sign-in-user", default=None,
                    help="user name to sign in with (needs --credential)")
    ap.add_argument("--sink-file", default=None,
                    help="test stand-in: append audit lines to FILE")
    try:
        a = ap.parse_args(argv)
    except SystemExit:
        return 2
    try:
        with open(a.pubkey_file, encoding="utf-8") as f:
            key = f.read().strip()
    except OSError as e:
        print("cannot read key: %s" % e, file=sys.stderr)
        return 2
    if not key or "\n" in key:
        print("key file must hold one non-empty line", file=sys.stderr)
        return 2
    want = change_line(a.server_id, key)
    if a.print_line:
        print(want)
        return 0
    need = ("driver", "provider", "ip", "hostname", "base", "survey",
            "survey_ok", "approved", "out")
    if any(getattr(a, n) is None for n in need) or \
            a.driver not in ("fake", "playwright"):
        print("missing or bad option", file=sys.stderr)
        return 2
    bad = provider_problem(a.provider)
    if bad:
        print(bad, file=sys.stderr)
        return 2
    if bool(a.credential) != bool(a.sign_in_user):
        print("--credential and --sign-in-user go together",
              file=sys.stderr)
        return 2
    try:
        last = check_survey(a.survey, a.server_id, a.ip, a.hostname)
        with open(a.provider, encoding="utf-8") as f:
            prov = fill_provider(json.load(f),
                                 {"base": a.base.rstrip("/"),
                                  "server_id": a.server_id})
        prov["add_ssh_key"]["label"]
    except Exception as e:
        print("refused: %s" % e, file=sys.stderr)
        return 2
    if a.survey_ok != "survey ok %s %s" % (a.server_id, last[:12]):
        print("--survey-ok does not match the survey", file=sys.stderr)
        return 2
    if a.approved != want:
        print("--approved is not the change line: " + want,
              file=sys.stderr)
        return 2
    if a.credential:
        if not isinstance(prov.get("sign_in"), dict):
            print("no sign_in block in the provider file", file=sys.stderr)
            return 2
        why = credential_refusal(a.credential)
        if why:
            print("credential file refused: %s" % why, file=sys.stderr)
            return 2
    step = prov["add_ssh_key"]
    target = {"server_id": a.server_id, "ip": a.ip, "hostname": a.hostname}
    driver = make_driver(a.driver, a.base, prov)
    log = AuditLog(a.out, make_sink(a.sink_file))
    cred = Credential(a.credential, CRED_TTL_S) if a.credential else None
    run = Runner(driver, log, target, prov["allow_pages"],
                 prov["deny_labels"], cred)
    log.add("", "change start: add-ssh-key, survey %s" % last[:12],
            "change")
    log.add("", "target %s %s %s" % (a.server_id, a.ip, a.hostname),
            "change")
    rc = 0
    run.install_signal_stop()
    try:
        if cred:
            sign_in_first(run, prov, a.sign_in_user)
        run.open(prov["server_url"])
        run.click(step["label"], a.approved)
        run.type_into(step["field"], key, a.approved)
        run._note("change done", "change")
        run.stop("change done")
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
