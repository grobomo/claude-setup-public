#!/usr/bin/env python3
"""Pain runbooks (#1785, Phase 3 step 4). usage: runbook.py NAME CASE_ID

Each runbook is idempotent: run twice, the same result. They change only the
hub (tasks, with an Idempotency-Key) and files under PAIN_CTL_DIR (flags that
the merge router, the sync role and the runner read once Phase 5 wires them),
and restart-unit, which only writes a request file (restart/UNIT.req, validated
unit name; #2156). The responder runs as a dynamic user with no user manager,
so a job of the main user (apply_restarts.py) does the systemctl --user call.
route-now (#3833) writes route-now.req (the case id) for
tools/route-if-run-ended, then waits for route-now.done newer than the request
and an idle-with-work input newer than that, or PAIN_ROUTE_NOW_WAIT_S (300).
Exit: 0 done, 2 nothing valid to act on, 4 no handoff in the journal.
Hub socket: PAIN_HUB_SOCKET (the responder sets it).
"""
import json, os, re, sys, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import responder  # noqa: E402  (call)

SUBJECT = re.compile(r"^[A-Za-z0-9._#:/ -]{1,80}$")
UNIT = re.compile(r"^[a-z0-9@._-]{1,64}\.(service|timer)$")


def ctl_dir():
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.environ.get("PAIN_CTL_DIR") or os.path.join(base, "pain", "ctl")


def safe(s):
    return re.sub(r"[^A-Za-z0-9._-]", "_", s)


def put(path, text):
    """Atomic write (temp file, rename): a kill -9 leaves the old or the new file."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = "%s.tmp%d" % (path, os.getpid())
    with open(tmp, "w") as f:
        f.write(text)
    os.replace(tmp, path)


def hub(method, path, body=None, key=None):
    st, out = responder.call(os.environ["PAIN_HUB_SOCKET"], method, path, body, key=key)
    if st >= 300:
        raise RuntimeError("hub %s %s: %s" % (method, path, st))
    return out


def subjects(case):
    return [s for s in case.get("subjects", []) if SUBJECT.match(s)]


def enqueue(prefix):
    def run(case):
        subs = subjects(case)
        for s in subs:
            hub("POST", "/tasks", {"title": "%s: %s" % (prefix, s), "payload": {"case_id": case["id"], "subject": s}},
                key="pain-%s-%s-%s" % (prefix, case["id"], safe(s)))
        return 0 if subs else 2
    return run


def restart_dir():
    return os.environ.get("PAIN_RESTART_DIR") or os.path.join(ctl_dir(), "restart")


def restart_unit(case):
    """Ask for a restart: one request file per valid unit (rewritten, so its mtime is the request time)."""
    units = [s for s in case.get("subjects", []) if UNIT.match(s)]
    for u in units:
        put(os.path.join(restart_dir(), u + ".req"), "case %s\n" % case["id"])
    return 0 if units else 2


def resync(case):
    subs = subjects(case)
    for s in subs:
        put(os.path.join(ctl_dir(), "resync", safe(s) + ".req"), "case %s\n" % case["id"])
    return 0 if subs else 2


def freeze(case):
    put(os.path.join(ctl_dir(), "merges.frozen"), "case %s\n" % case["id"])
    return 0


def slow(case):
    put(os.path.join(ctl_dir(), "slots"), "1\n")
    return 0


def idle_input():
    d = os.environ.get("PAIN_INPUTS_DIR")
    return os.environ.get("PAIN_IDLE_FILE") or (os.path.join(d, "idle-with-work") if d else "")


def mtime(path):
    try:
        return os.stat(path).st_mtime_ns
    except OSError:
        return None


def route_now(case):
    """Ask for one forced router pass (#3833); wait until it ran and the idle input is fresh."""
    req, done = os.path.join(ctl_dir(), "route-now.req"), os.path.join(ctl_dir(), "route-now.done")
    put(req, "case %s\n" % case["id"])
    end = time.time() + float(os.environ.get("PAIN_ROUTE_NOW_WAIT_S", "300"))
    poll = float(os.environ.get("PAIN_ROUTE_NOW_POLL_S", "5"))
    while True:
        r, d, i = mtime(req), mtime(done), mtime(idle_input())
        if r is not None and d is not None and i is not None and d > r and i > d:
            return 0
        if time.time() >= end:
            return 0
        time.sleep(poll)


def handoff_text(body):
    """File text for a handoff entry: the runner's status and summary (outcome.finish),
    plus `text` from older entries. Empty when it has neither summary nor text (#3004)."""
    body = body if isinstance(body, dict) else {}
    summary, text = str(body.get("summary") or ""), str(body.get("text") or "")
    if not (summary.strip() or text.strip()):
        return ""
    parts = ["Status: %s" % body["status"]] if body.get("status") else []
    return "\n\n".join(parts + [x for x in (summary, text) if x])


def restore_handoff(case):
    """Newest journal entry of type `handoff` (contract JournalEntry) back to a file."""
    subs, missing = subjects(case), False
    for s in subs:
        entries = hub("GET", "/journal?task=" + s.replace(" ", "%20"))["entries"]
        hand = [e for e in entries if e["type"] == "handoff"]
        if not hand:
            missing = True
            continue
        last = max(hand, key=lambda e: (e["at"], e["id"]))
        text = handoff_text(last.get("body"))
        if not text:
            missing = True  # an empty entry restores nothing: the sensor would not clear
            continue
        put(os.path.join(ctl_dir(), "handoff", safe(s) + ".md"), text)
    return 4 if missing else (0 if subs else 2)


RUNBOOKS = {"retry-task": enqueue("retry"), "requeue-review": enqueue("review"), "restart-unit": restart_unit,
            "resync-from-hub": resync, "freeze-merges": freeze, "slow-down": slow,
            "restore-handoff": restore_handoff, "diagnose-only": lambda case: 0,
            "route-now": route_now}


def main():
    if len(sys.argv) != 3 or sys.argv[1] not in RUNBOOKS:
        print("usage: runbook.py NAME CASE_ID", file=sys.stderr)
        return 2
    case = next((c for c in hub("GET", "/cases")["cases"] if c["id"] == sys.argv[2]), None)
    if not case:
        print("no such case", file=sys.stderr)
        return 2
    return RUNBOOKS[sys.argv[1]](case)


if __name__ == "__main__":
    sys.exit(main())
