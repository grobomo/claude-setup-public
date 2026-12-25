#!/usr/bin/env python3
"""verify.py: do the hub tasks match the open board cards? (#1803, exit test X0, part of #1728)
Run: python3 -I verify.py --socket HUB --repo OWNER/REPO [--since T0]
Reads the open cards with `gh api` (read only) and compares each with the hub view (follow.py):
present both ways, title, column, label set, priority, linked PR. Prints the counts, then one
line per mismatch with its field. With --since: a mismatched card whose updated_at is newer
than T0 is listed "changed since", the board is re-read once and those cards must match then.
Exit 0 = zero mismatches, 1 = mismatches or error. Closed cards are not compared (plan)."""
import argparse
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mlog  # noqa: E402
from follow import FIELDS, HubError, hub_view, read_board, ts  # noqa: E402


def diffs(board, view):
    """[(card, field, board value, hub value)] for open cards; 'present' when one side lacks it."""
    out = []
    bn = {c["number"]: c for c in board if c["state"] == "open"}
    hn = {n: v for n, v in view.items() if not v.get("closed")}
    for n in sorted(set(bn) | set(hn)):
        if n not in hn:
            out.append((n, "present", "board", "missing in hub"))
        elif n not in bn:
            out.append((n, "present", "missing on board", "hub"))
        else:
            out += [(n, k, bn[n][k], hn[n].get(k)) for k in FIELDS if bn[n][k] != hn[n].get(k)]
    return out


def verify(sock, repo, since=None, reader=read_board, log=print):
    board, view = reader(repo), hub_view(sock)
    found = diffs(board, view)
    if since and found:
        upd = {c["number"]: c["updated_at"] for c in board}
        late = sorted({d[0] for d in found if d[0] in upd and ts(upd[d[0]]) > ts(since)})
        if late:
            for n in late:
                log("CHANGED-SINCE #%s (updated %s, after T0 %s): re-read once" % (n, upd[n], since))
            board = reader(repo)
            found = [d for d in found if d[0] not in late] + [d for d in diffs(board, view) if d[0] in late]
    nb = sum(1 for c in board if c["state"] == "open")
    nh = sum(1 for v in view.values() if not v.get("closed"))
    log("board_open=%d hub_open=%d mismatches=%d" % (nb, nh, len(found)))
    for n, k, b, h in sorted(found, key=lambda d: (d[0], d[1])):
        log("MISMATCH #%s %s: board=%r hub=%r" % (n, k, b, h))
        mlog.log("verify_mismatch", 2, "#%s" % n, "%s: board=%r hub=%r" % (k, b, h))
    return found


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--socket", required=True)
    ap.add_argument("--repo", required=True)
    ap.add_argument("--since", help="import start T0, ISO UTC")
    a = ap.parse_args(argv)
    try:
        return 1 if verify(a.socket, a.repo, a.since) else 0
    except (HubError, OSError, KeyError, ValueError) as e:
        print("FAIL verify.py: %s" % e, file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
