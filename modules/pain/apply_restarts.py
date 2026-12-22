#!/usr/bin/env python3
"""User-side restarter for the pain runbook restart-unit (#2156).
usage: apply_restarts.py   (run by a timer of the MAIN user, never the responder)

The responder is a dynamic user with no user manager, so restart-unit only
writes REQ_DIR/UNIT.req. This job restarts each requested unit with
`systemctl --user try-restart`, but only when the unit name passes the same
UNIT check as the runbook and the request is newer than the last restart it
made (mark files under DONE_DIR). It needs no root and never deletes requests:
the responder owns that directory. Run twice, the second run does nothing.
Env: PAIN_RESTART_DIR (default PAIN_CTL_DIR/restart or ~/.local/state/pain/ctl/restart),
PAIN_RESTART_DONE (default ~/.local/state/pain/restart-done).
"""
import os, re, subprocess, sys

UNIT = re.compile(r"^[a-z0-9@._-]{1,64}\.(service|timer)$")


def state():
    return os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")


def main():
    req = os.environ.get("PAIN_RESTART_DIR") or os.path.join(
        os.environ.get("PAIN_CTL_DIR") or os.path.join(state(), "pain", "ctl"), "restart")
    done = os.environ.get("PAIN_RESTART_DONE") or os.path.join(state(), "pain", "restart-done")
    try:
        names = sorted(os.listdir(req))
    except OSError:
        return 0
    os.makedirs(done, exist_ok=True)
    for n in names:
        unit = n[:-4] if n.endswith(".req") else ""
        if not UNIT.match(unit):
            continue
        mark = os.path.join(done, unit)
        try:
            at = os.stat(os.path.join(req, n)).st_mtime_ns
            if os.path.exists(mark) and os.stat(mark).st_mtime_ns >= at:
                continue
        except OSError:
            continue
        subprocess.run(["systemctl", "--user", "try-restart", unit], check=False, timeout=120)
        open(mark, "w").close()  # plain-write: empty mark, only its mtime counts
    return 0


if __name__ == "__main__":
    sys.exit(main())
