#!/usr/bin/env python3
"""Dispatcher (rebuild Phase 4-4, #1780): ONE pass, then exit.

usage: dispatch.py --sock HUB_SOCKET [--state-dir DIR] [--role ROLE]
                   [--ttl S] [--slots-file F] [--run-task PATH] [--roles-dir DIR] [--token T]

A user timer (modules/runner/runner.timer.draft) runs a pass. A pass:
 1 takes a lock file in the state dir (one pass at a time; busy -> exit 0);
 2 lists ready tasks (the call also makes the hub expire dead leases);
   a task with a hold is skipped, whatever the reason (#2267);
   a task is skipped unless its role's pair is "new" (LY, #3278, part
   of #1728): secretary/reporter -> replies, reviewer -> review,
   builder/planner -> builds. No payload role = no pair = skipped,
   except a board-card task (#3337): with builds new it starts as builder
   if its labels (payload overlaid by board.update entries) hold worker-ok
   and neither blocked nor manager (taskcard.builder_skip), else is skipped;
 3 per task, counts FAILED attempts from the journal (below); at the limit
   it raises pain `run.died` once and leaves the task alone;
 4 asks the limiter (limiter.py: slots, RAM, usage wait; replies first);
 5 claims a lease (409 = another dispatcher won: skip), journals a
   `dispatch` entry (attempt number, why the last run failed), starts
   run-task detached. It waits for nothing and keeps nothing: a crash
   loses nothing, the lease expires and the next pass retries.

Attempt count (no contract change; the hub has no attempt field): a
`dispatch` entry not followed by a `handoff` entry (before the next
`dispatch`) is a failed run: run-task failure, kill -9 of the scope,
lease expiry. A `continue` handoff is progress, not a failure, so a task
that needs three runs stays on attempt 1. Attempt = failures + 1; at
MAX_ATTEMPTS failures the task is given up. Stdlib only.
"""
import argparse
import fcntl
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, HERE)
import heartbeat  # noqa: E402
import limiter  # noqa: E402
import importlib.util  # noqa: E402

ROLE_PAIR = {"secretary": "replies", "reporter": "replies", "reviewer": "review",
             "builder": "builds", "planner": "builds"}  # LY (#3278)


def _load_cutover():  # same way as modules/phase5/replies_live.py
    spec = importlib.util.spec_from_file_location(
        "cutover", os.path.join(HERE, "..", "cutover", "cutover.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


cutover = _load_cutover()


def _load(name, *parts):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, *parts))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


taskcard = _load("taskcard", "..", "sync", "taskcard.py")
follow = _load("follow", "..", "ingest", "follow.py")

MAX_ATTEMPTS = 3  # master Flow B


def attempts(entries):
    """(failed run count, reason of the newest failure, gave_up?, dispatch count)."""
    failed, reason, open_run, n, gave_up = 0, "", False, 0, False
    for e in entries:
        t, b = e.get("type"), e.get("body") or {}
        if t == "dispatch":
            if open_run:
                failed += 1
            open_run, n = True, n + 1
        elif t == "handoff":
            open_run = False
        elif t == "run_event" and b.get("outcome") == "failed":
            reason = str(b.get("reason") or "")
        elif t == "run_event" and b.get("outcome") == "gave_up":
            gave_up = True
    if open_run:  # newest run has no handoff; the caller only asks about ready tasks
        failed += 1
        reason = reason or "run ended with no handoff (killed, or the lease expired)"
    return failed, reason, gave_up, n


order = limiter.order


def free_account(state_dir, slots):
    """First account of a local slot that no live pid file in running/ names, else None.
    Card MG (#3285, part of #1728, #2274): the run starts as that account.
    A pid file is 'PID ACCOUNT'; the pid stays first because limiter.py reads
    os.kill(int(f.read().split()[0]), 0)."""
    used = set()
    d = os.path.join(state_dir, "running")
    for name in os.listdir(d) if os.path.isdir(d) else []:
        try:  # read and probe apart: a PermissionError from open() is not a live pid (#3288)
            with open(os.path.join(d, name)) as f:
                parts = f.read().split()
            pid = int(parts[0])
        except (OSError, ValueError, IndexError):
            continue  # unreadable or malformed: it holds no account
        try:
            os.kill(pid, 0)
        except PermissionError:
            pass  # alive, owned by another user (the run's account)
        except OSError:
            continue  # dead: it holds no account
        if len(parts) > 1:
            used.add(parts[1])
    for s in (slots or {}).get("slots", []):
        if s.get("host") == "local" and s.get("account") and s["account"] not in used:
            return s["account"]
    return None


def start_run_task(a, task, lease, role, seq, account):
    runs = os.path.join(a.state_dir, "runs")
    os.makedirs(runs, exist_ok=True)
    run_dir = os.path.join(runs, "%s-%d" % (task["id"], seq))
    argv = [sys.executable, "-I", a.run_task, "--task", task["id"], "--lease", lease["id"],
            "--role", role, "--sock", a.sock, "--run-dir", run_dir,
            "--roles-dir", a.roles_dir, "--account", account]
    if a.token:  # default: run-task reads the account token itself (#2649)
        argv += ["--token", a.token]
    if a.ttl:
        argv += ["--ttl", str(a.ttl)]
    with open(run_dir + ".log", "ab") as log:
        p = subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=log, stderr=log,
                             start_new_session=True)  # own group: a test can kill the scope
    pid_dir = os.path.join(a.state_dir, "running")
    os.makedirs(pid_dir, exist_ok=True)
    with open(os.path.join(pid_dir, task["id"] + ".pid"), "w") as f:  # plain-write: one small file
        f.write("%d %s\n" % (p.pid, account))
    return p.pid


def one_pass(a):
    """Returns a list of (task id, what happened)."""
    def hub(m, p, b=None):
        return heartbeat.call(a.sock, m, p, b, a.token)
    out = []
    st, body = hub("GET", "/tasks?state=ready")
    if st != 200:
        raise OSError("hub refused the task list: %s" % st)
    for task in order(body["tasks"]):
        tid = task["id"]
        if task.get("hold"):  # held (#2267): a hold means wait, never start
            out.append((tid, "held: %s" % task["hold"]))
            continue
        payload = task.get("payload") or {}
        j = None
        role = payload.get("role")
        if role is None and taskcard.card_of(payload) is not None:  # #3337: a board card
            if not cutover.is_new("builds"):
                out.append((tid, "pair not new: builds"))
                continue
            _, j = hub("GET", "/journal?task=" + tid)
            v = follow.overlay(dict(task, title=task.get("title") or ""), (j or {}).get("entries"))
            why = taskcard.builder_skip(v.get("labels"))
            if why:
                out.append((tid, "not a builder task: %s" % why))
                continue
            role = "builder"
        pair = ROLE_PAIR.get(role)  # LY (#3278)
        if pair is None or not cutover.is_new(pair):
            out.append((tid, "pair not new: %s" % (pair or "no role")))
            continue
        if j is None:
            _, j = hub("GET", "/journal?task=" + tid)
        failed, reason, gave_up, seq = attempts((j or {}).get("entries", []))
        if gave_up:
            continue
        if failed >= MAX_ATTEMPTS:
            hub("POST", "/pain", {"kind": "run.died", "source": "dispatcher", "task_id": tid,
                                  "text": "task %s died %d times: %s" % (tid, failed, reason),
                                  "fingerprint": "run.died:" + tid, "severity": 2,
                                  "evidence": os.path.join(a.state_dir, "runs", tid + "-*")})
            hub("POST", "/journal", {"task": tid, "type": "run_event",
                                     "body": {"outcome": "gave_up", "failed_runs": failed}})
            out.append((tid, "gave up"))
            continue
        state = limiter.gather(a.state_dir, a.slots_file)
        verdict, why, pains = limiter.decide({"task": task, "role": role}, state)
        for kind, text in pains:
            hub("POST", "/pain", {"kind": kind, "source": "limiter", "task_id": tid, "text": text,
                                  "fingerprint": kind, "severity": 2})
        if verdict != "admit":
            out.append((tid, "%s: %s" % (verdict, why)))
            continue
        account = free_account(a.state_dir, limiter.read_slots(a.slots_file))
        if account is None:  # card MG (#3285): no account to run as, so no claim
            out.append((tid, "wait: no free account"))
            continue
        st, lease = hub("POST", "/tasks/%s/claim" % tid, {"ttl": a.ttl or 900})
        if st == 409:
            out.append((tid, "lost the claim"))
            continue
        if st != 201:
            out.append((tid, "claim refused: %s" % st))
            continue
        hub("POST", "/journal", {"task": tid, "type": "dispatch", "body": {
            "attempt": failed + 1, "run": seq + 1, "previous_failure": reason if failed else ""}})
        start_run_task(a, task, lease, role, seq + 1, account)
        out.append((tid, "started attempt %d" % (failed + 1)))
    return out


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--sock", required=True)
    ap.add_argument("--state-dir", default=os.path.join(
        os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "claude-runner"))
    ap.add_argument("--role", default="builder")
    ap.add_argument("--ttl", type=int)
    ap.add_argument("--token", default=None)
    ap.add_argument("--run-task", default=os.path.join(HERE, "run-task"))
    ap.add_argument("--slots-file", default=limiter.SLOTS_FILE)
    ap.add_argument("--roles-dir", default=os.path.join(HERE, "roles"))
    a = ap.parse_args(argv)
    if not a.role.isalnum():
        ap.error("--role must be a plain name")
    os.makedirs(a.state_dir, exist_ok=True)
    lock = open(os.path.join(a.state_dir, "dispatch.lock"), "w")  # plain-write: lock file, no content
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        print("dispatch: another pass is running")
        return 0
    try:
        res = one_pass(a)
    except OSError as e:
        print("dispatch: hub down, nothing done: %s" % e, file=sys.stderr)
        return 1
    counts = {}
    for tid, what in res:  # card MG (#3285): one line per task only for these
        if what.startswith(("started", "gave up", "lost the claim", "claim refused")):
            print("%s: %s" % (tid, what))
        else:  # else one count line per reason (the text before the first colon)
            r = what.split(":")[0]
            counts[r] = counts.get(r, 0) + 1
    for r, n in counts.items():
        print("%d tasks: %s" % (n, r))
    return 0


if __name__ == "__main__":
    sys.exit(main())
