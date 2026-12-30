#!/usr/bin/env python3
"""Print a change session's summary for the customer (#3582, pin of #1199).

  change_summary.py --change DIR --server-id ID --ip IP --hostname HOST

Reads DIR/actions.jsonl (run_change.py) and checks it the way
survey_summary.py does: the hash chain is intact, line 2 is the target
line for the given ID, IP and hostname, a click line carries the
approved change line for this ID, the log holds exactly one click and
exactly one "type into" record (an allow rule: any extra click or typed
field, on any label, is refused, #4010; the one sign-in block that
sign_in.py writes after the target line, when run_change.py was given
--credential, is not counted, #4196), the log ends in "change done" then
"session closed" (#3805; "session still open" and a STOP line are refused). Then prints
  target ID IP HOST
  approved change add-ssh-key ID KEYHASH12
  change done ID HASH12    (last line; HASH12 = first 12 chars of the
                            last log line's hash: the customer sends it back)
Exit: 0 good, 2 bad usage or a bad log (one line on stderr says why;
no "change done" line is printed). It only reads.
"""
import argparse
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from console_runner import verify_chain  # noqa: E402
from survey_summary import sign_in_block  # noqa: E402


def summarize(d, sid, ip, host):
    """Return the three output lines, or raise ValueError."""
    try:
        with open(os.path.join(d, "actions.jsonl"), encoding="utf-8") as f:
            lines = f.read().splitlines()
        chain_ok = bool(lines) and verify_chain(lines)
        recs = [json.loads(x) for x in lines]
    except (OSError, ValueError, KeyError, TypeError) as e:
        raise ValueError("change log unreadable or chain broken: %s" % e)
    if len(recs) < 3 or not chain_ok:
        raise ValueError("change log is empty or its chain is broken")
    want = "target %s %s %s" % (sid, ip, host)
    if recs[1]["action"] != want:
        raise ValueError("change target line is not: " + want)
    if len(recs) < 4 or recs[-2]["action"] != "change done" \
            or recs[-1]["action"] != "session closed":
        raise ValueError("change did not end in 'change done' then "
                         "'session closed'")
    try:
        skip = sign_in_block(recs)
    except ValueError:
        raise ValueError("change log lines 3-6 are not a sign-in block")
    prefix = "change add-ssh-key %s " % sid
    body = [r for n, r in enumerate(recs) if n not in skip]
    clicks = [r for r in body if r["action"].startswith("click")]
    types = [r for r in body if r["action"].startswith("type")]
    if len(clicks) != 1 or len(types) != 1:
        raise ValueError("change log must hold exactly one click and one "
                         "type record (found %d and %d)"
                         % (len(clicks), len(types)))
    if not all(r["approval"].startswith(prefix) for r in clicks + types):
        raise ValueError("the click and the type record must both carry "
                         "the approved change line")
    appr = [clicks[0]["approval"]]
    return [want, "approved " + appr[0],
            "change done %s %s" % (sid, recs[-1]["hash"][:12])]


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    for a in ("change", "server-id", "ip", "hostname"):
        ap.add_argument("--" + a, required=True)
    try:
        a = ap.parse_args(argv)
    except SystemExit:
        return 2
    try:
        out = summarize(a.change, a.server_id, a.ip, a.hostname)
    except ValueError as e:
        print("change summary refused: %s" % e, file=sys.stderr)
        return 2
    print("\n".join(out))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
