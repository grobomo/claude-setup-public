"""Exit check of an assisted run (#3832, phase 2.4 of #1199).

Reads only. Prints one line per part, "ok PART: ..." or "FAIL PART: why",
and exits 0 when every part is ok, else 1 (2 for bad usage). Parts:
  survey      the survey log chain verifies and its last two lines are
              "survey done" then "session closed" (#3984: a log ending in
              "survey done" alone, "session check skipped" or "session
              still open" fails: the console session may still be open)
  change      the change log chain verifies and its last two lines are
              "change done" then "session closed" (same rule);
              its start line names the last hash of this --survey log
              (so the same survey and the same server)
  recap       an ansible recap file: at least one host, every host has
              failed=0 and unreachable=0
  credential  the credential file path no longer exists
  log copy    the received (log host) copy holds both session logs, equal
              line for line (log_sender.py check rules)

Usage: python3 -I check_run_done.py --survey DIR --change DIR
         --recap FILE --credential PATH --received FILE
"""
import argparse
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from console_runner import verify_chain  # noqa: E402
from log_sender import compare, lines_from_syslog, own_session  # noqa: E402


def read_log(d):
    with open(os.path.join(d, "actions.jsonl"), encoding="utf-8") as f:
        return [x for x in f.read().splitlines() if x]


def check_chain(d, final):
    try:
        lines = read_log(d)
        if not lines:
            return False, "log is empty"
        if not verify_chain(lines):
            return False, "chain is broken"
        acts = [json.loads(x)["action"] for x in lines]
    except (OSError, ValueError, KeyError, TypeError) as e:
        return False, "cannot read log: %s" % e
    if len(acts) < 2 or acts[-2] != final or acts[-1] != "session closed":
        if acts[-1] == final:
            return False, "logout check missing (no session closed line)"
        if acts[-2:-1] == [final]:
            return False, ("logout check missing (log ends in %r, "
                           "not 'session closed')" % acts[-1])
        return False, "log does not end in %r then 'session closed'" % final
    return True, "%d lines, ends in %r, 'session closed'" % (len(lines), final)


def check_pair(change_dir, survey_dir):
    """The change log names this survey's last hash (the hash chain covers
    the survey's server id, so a survey of another server differs too)."""
    try:
        cl = [json.loads(x) for x in read_log(change_dir)]
        sl = [json.loads(x) for x in read_log(survey_dir)]
        want = "survey " + sl[-1]["hash"][:12]
        if not cl[0]["action"].endswith(", " + want):
            return False, "change log was not made from this survey"
    except (OSError, ValueError, KeyError, TypeError, IndexError) as e:
        return False, "cannot compare logs: %s" % e
    return True, "made from this survey"


def check_recap(path):
    try:
        with open(path, errors="replace") as f:
            text = f.read()
    except OSError as e:
        return False, "cannot read %s" % e.filename
    hosts = 0
    bad = []
    for ln in text.splitlines():
        m = re.match(r"^\s*(\S+)\s*:.*\bfailed=(\d+)", ln)
        if not m:
            continue
        hosts += 1
        u = re.search(r"\bunreachable=(\d+)", ln)
        if int(m.group(2)) or (u and int(u.group(1))):
            bad.append(m.group(1))
    if not hosts:
        return False, "no host line with failed= found"
    if bad:
        return False, "host failed or unreachable: " + " ".join(bad)
    return True, "%d hosts, all failed=0" % hosts


def check_credential(path):
    if os.path.lexists(path):
        return False, "credential file still present"
    return True, "credential file is gone"


def check_copy(dirs, path):
    try:
        with open(path, errors="replace") as f:
            received = lines_from_syslog(f.read())
        for name, d in dirs:
            local = read_log(d)
            if not local:
                return False, "%s log is empty" % name
            seq = compare(local, own_session(local, received))
            if seq is not None:
                return False, "%s differs from the copy at seq %s" % (name, seq)
    except OSError as e:
        return False, "cannot read %s" % (e.filename or path)
    return True, "survey and change logs equal the received copy"


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    for n in ("survey", "change", "recap", "credential", "received"):
        ap.add_argument("--" + n, required=True)
    a = ap.parse_args(argv)
    change = check_chain(a.change, "change done")
    if change[0] and check_chain(a.survey, "survey done")[0]:
        pair = check_pair(a.change, a.survey)
        change = (pair[0], change[1] + "; " + pair[1]) if pair[0] else pair
    results = [
        ("survey", check_chain(a.survey, "survey done")),
        ("change", change),
        ("recap", check_recap(a.recap)),
        ("credential", check_credential(a.credential)),
        ("log copy", check_copy([("survey", a.survey), ("change", a.change)],
                                a.received)),
    ]
    bad = 0
    for part, (ok, why) in results:
        if not ok:
            bad += 1
        print("%s %s: %s" % ("ok" if ok else "FAIL", part, why))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
