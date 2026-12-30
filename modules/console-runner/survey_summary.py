#!/usr/bin/env python3
"""Print a survey session's summary for the customer (#3542, pin of #1199).

  survey_summary.py --survey DIR --server-id ID --ip IP --hostname HOST
                    [--allow-unchecked-session]

Reads DIR/actions.jsonl (run_survey.py) and checks it the way run_change.py
does: the hash chain is intact, line 2 is the target line for the given
ID, IP and hostname, the log ends in "survey done" then "session closed"
(the logout check passed). A log that ends in "survey done" or in
"session check skipped..." has no logout check: it is refused (#3768)
unless --allow-unchecked-session is given; then one line says the logout
check was not done. "session still open" is always refused.
A survey is read-only: a log that holds a "click ..." or "type into ..."
line is refused (#3961), even when the chain verifies and the log ends
in "survey done" then "session closed". One block is allowed (#4143):
the one sign_in.py writes when run_survey.py gets --credential: right
after the target line, two "type into F (value masked)" lines, one
"click L" line and "signed in (MFA approved)", all with approval
sign-in, before the first open. Any other click or type line, or a
second block, is still refused. Then prints
  target ID IP HOST
  pages opened N
  logout check not done    (only with --allow-unchecked-session)
  survey ok ID HASH12      (last line; HASH12 = first 12 chars of the
                            last log line's hash: the customer sends it back)
Exit: 0 good, 2 bad usage or a bad log (one line on stderr says why;
no "survey ok" line is printed). It only reads.
"""
import argparse
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from console_runner import verify_chain  # noqa: E402


def sign_in_block(recs):
    """Indexes of the sign-in block (lines 3-6), or () when line 3 is
    not a type line. A block that is not exactly what sign_in.py writes
    raises ValueError."""
    if len(recs) < 7 or not recs[2]["action"].startswith("type into "):
        return ()
    a = [r["action"] for r in recs[2:6]]
    ok = (all(x.startswith("type into ") and x.endswith(" (value masked)")
              for x in a[:2])
          and a[2].startswith("click ") and a[3] == "signed in (MFA approved)"
          and all(r["approval"] == "sign-in" for r in recs[2:6]))
    if not ok:
        raise ValueError("survey log lines 3-6 are not a sign-in block")
    return (2, 3, 4, 5)


def summarize(d, sid, ip, host, allow_unchecked=False):
    """Return the three output lines, or raise ValueError."""
    try:
        with open(os.path.join(d, "actions.jsonl"), encoding="utf-8") as f:
            lines = f.read().splitlines()
        chain_ok = bool(lines) and verify_chain(lines)
        recs = [json.loads(x) for x in lines]
    except (OSError, ValueError, KeyError, TypeError) as e:
        raise ValueError("survey log unreadable or chain broken: %s" % e)
    if len(recs) < 3 or not chain_ok:
        raise ValueError("survey log is empty or its chain is broken")
    want = "target %s %s %s" % (sid, ip, host)
    if recs[1]["action"] != want:
        raise ValueError("survey target line is not: " + want)
    acts = [r["action"] for r in recs]
    skip = sign_in_block(recs)
    for n, x in enumerate(acts, 1):
        if n - 1 in skip:
            continue
        if x.startswith(("click ", "type into ")):
            raise ValueError("survey log line %d is a %s action, a survey "
                             "must be read-only: %s"
                             % (n, x.split()[0], x))
    # "survey done", then (#3654) the session check line; "session
    # still open" is never accepted
    last = acts[-1]
    after_done = len(acts) > 1 and acts[-2] == "survey done"
    unchecked = last == "survey done" or (
        after_done and last.startswith("session check skipped"))
    if not (unchecked or (after_done and last == "session closed")):
        raise ValueError("survey did not end in 'survey done'")
    note = []
    if unchecked:
        if not allow_unchecked:
            raise ValueError("the logout check is missing: the log has no "
                             "'session closed' line (use "
                             "--allow-unchecked-session to accept)")
        note = ["logout check not done"]
    pages = sum(1 for r in recs if r["action"] == "open")
    return [want, "pages opened %d" % pages] + note + [
            "survey ok %s %s" % (sid, recs[-1]["hash"][:12])]


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    for a in ("survey", "server-id", "ip", "hostname"):
        ap.add_argument("--" + a, required=True)
    ap.add_argument("--allow-unchecked-session", action="store_true")
    try:
        a = ap.parse_args(argv)
    except SystemExit:
        return 2
    try:
        out = summarize(a.survey, a.server_id, a.ip, a.hostname,
                        a.allow_unchecked_session)
    except ValueError as e:
        print("survey summary refused: %s" % e, file=sys.stderr)
        return 2
    print("\n".join(out))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
