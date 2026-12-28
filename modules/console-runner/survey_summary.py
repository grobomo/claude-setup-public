#!/usr/bin/env python3
"""Print a survey session's summary for the customer (#3542, pin of #1199).

  survey_summary.py --survey DIR --server-id ID --ip IP --hostname HOST

Reads DIR/actions.jsonl (run_survey.py) and checks it the way run_change.py
does: the hash chain is intact, line 2 is the target line for the given
ID, IP and hostname, the last line is "survey done". Then prints
  target ID IP HOST
  pages opened N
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


def summarize(d, sid, ip, host):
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
    # "survey done", then (#3654) the session check line; "session
    # still open" is never accepted
    if not (acts[-1] == "survey done" or (
            len(acts) > 1 and acts[-2] == "survey done"
            and (acts[-1] == "session closed"
                 or acts[-1].startswith("session check skipped")))):
        raise ValueError("survey did not end in 'survey done'")
    pages = sum(1 for r in recs if r["action"] == "open")
    return [want, "pages opened %d" % pages,
            "survey ok %s %s" % (sid, recs[-1]["hash"][:12])]


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    for a in ("survey", "server-id", "ip", "hostname"):
        ap.add_argument("--" + a, required=True)
    try:
        a = ap.parse_args(argv)
    except SystemExit:
        return 2
    try:
        out = summarize(a.survey, a.server_id, a.ip, a.hostname)
    except ValueError as e:
        print("survey summary refused: %s" % e, file=sys.stderr)
        return 2
    print("\n".join(out))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
