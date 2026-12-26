#!/usr/bin/python3 -I
"""Open one manager card per spot-check problem answer (#3238, plan C4,
part of #1728).

usage: open-spotcheck-card.py CHAIN
Reads the `spot-answer` lines (receive-answer.py, #3225) of CHAIN. For
each answer "problem" whose (week, card) has no `trust-down` line yet:
runs the board command PAIN_SPOTCHECK_BOARD_CMD (shlex split, no shell)
with the title as its last argument and the body on stdin; it must exit
0 and print the new card number. Then appends one chain line
{"kind":"trust-down","week","card","nonce","manager_card"}.
A second problem answer for the same week and card opens nothing.
An "ok" answer opens nothing. All under a lock on CHAIN.lock.
PAIN_SPOTCHECK_BOARD_CMD unset: dry run, prints each card it would open
and writes nothing.
Exit 0 done. Exit 1 a board call failed (that card has no line, so the
next run retries it). Exit 2 usage, broken or unreadable chain.
"""
import fcntl, json, os, shlex, subprocess, sys, time

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, HERE)
import pain_chain  # noqa: E402


def todo(chain):
    done, out = set(), []
    for line in pain_chain._lines(chain):
        d = json.loads(line).get("data")
        if not isinstance(d, dict):
            continue
        key = (d.get("week"), d.get("card"))
        if d.get("kind") == "trust-down":
            done.add(key)
        elif d.get("kind") == "spot-answer" and d.get("answer") == "problem":
            out.append(d)
    seen, res = set(done), []
    for d in out:
        key = (d.get("week"), d.get("card"))
        if key not in seen:
            seen.add(key)
            res.append(d)
    return res


def open_card(cmd, d):
    title = "Spot-check problem: #%s (%s)" % (d["card"], d["week"])
    body = ("The user marked merged card #%s as a problem in the %s "
            "spot check. Trust in its rating goes down: re-check it "
            "(part of #1728)." % (d["card"], d["week"]))
    try:
        p = subprocess.run(cmd + [title], input=body.encode(),
                           capture_output=True, timeout=120)
        num = int(p.stdout.decode("utf-8", "replace").strip().split()[-1]
                  .lstrip("#"))
    except (OSError, subprocess.TimeoutExpired, ValueError, IndexError):
        return None
    return num if p.returncode == 0 and num > 0 else None


def main(argv):
    if len(argv) != 2 or argv[1] in ("-h", "--help"):
        print(__doc__.strip())
        return 2
    chain = argv[1]
    if not os.path.isfile(chain):
        print("open-spotcheck-card: no chain file", file=sys.stderr)
        return 2
    cmd = shlex.split(os.environ.get("PAIN_SPOTCHECK_BOARD_CMD", ""))
    try:
        lockfd = os.open(chain + ".lock",
                         os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600)
    except OSError:
        print("open-spotcheck-card: lock file unusable", file=sys.stderr)
        return 2
    rc = 0
    try:
        fcntl.flock(lockfd, fcntl.LOCK_EX)
        try:
            ok = pain_chain.verify(chain)[0]
            items = todo(chain) if ok else []
        except (OSError, ValueError):
            ok = False
        if not ok:
            print("open-spotcheck-card: chain is broken", file=sys.stderr)
            return 2
        for d in items:
            if not cmd:
                print("dry run: would open card for #%s %s"
                      % (d.get("card"), d.get("week")))
                continue
            num = open_card(cmd, d)
            if num is None:
                print("open-spotcheck-card: board call failed for #%s"
                      % d.get("card"), file=sys.stderr)
                rc = 1
                continue
            pain_chain.append(chain, {
                "kind": "trust-down", "week": d["week"], "card": d["card"],
                "nonce": d.get("nonce"), "manager_card": num,
                "at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())})
    finally:
        os.close(lockfd)
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv))
