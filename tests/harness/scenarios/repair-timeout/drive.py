#!/usr/bin/env python3
"""Repair-run scenarios (#1793, plan rebuild-phase-2 E7 and E8). Real repair-run, fake claude.

usage: drive.py repair-timeout | repair-fail     env: REPO, HARNESS_DIR (run-scenario)
repair-timeout: fake claude blocks; the limit is scaled to 3 s; timeout stops it (124).
repair-fail: fake claude exits 1, then dies with 143; each gives one fail ping, a good tick
ping afterwards leaves the alert latched, repair-ok clears it.
"""
import atexit, glob, json, os, shutil, subprocess, sys, tempfile

REPO = os.environ["REPO"]
W = os.path.join(REPO, "modules", "watchdog")
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
STATE, DM, SPOOL = (os.path.join(T, n) for n in ("state", "deadman", "spool"))
for d in (STATE, DM):
    os.mkdir(d)
open(os.path.join(STATE, "repair-checks"), "w").write("seeded\n")
ENV = dict(os.environ, WATCHDOG_STATE=STATE, REPAIR_SPOOL=SPOOL, REPAIR_EVIDENCE_CMDS="true",
           REPAIR_LIMIT="3", REPAIR_KILL_AFTER="2", PYTHONPATH="",
           DEADMAN_SEND_CMD="env DEADMAN_DIR=%s %s/deadman/deadman-record" % (DM, os.path.dirname(W)))


def fail(msg):
    print("FAIL: " + msg)
    sys.exit(1)


def run(steps):
    p = os.path.join(T, "steps.json")
    json.dump(steps, open(p, "w"))
    r = subprocess.run(["python3", "-I", os.path.join(W, "repair-run")], env=dict(ENV, FAKE_CLAUDE_SCRIPT=p),
                       capture_output=True, text=True, timeout=60)
    return r.returncode


def ping():
    return json.load(open(os.path.join(DM, "ping.json")))


def handoffs():
    return sorted(glob.glob(os.path.join(SPOOL, "handoff-*.json")))


def send(state):
    subprocess.run([os.path.join(W, "..", "deadman", "deadman-ping"), state], env=ENV, check=True)


def timeout():
    rc = run([{"block": True}])
    if rc not in (124, 143):
        fail("a run past its limit exited %d, want 124 or 143" % rc)
    if len(handoffs()) != 1 or json.load(open(handoffs()[0]))["status"] != "timeout":
        fail("no timeout handoff")
    if not ping().get("failed"):
        fail("a timeout sent no fail ping")


def failing():
    for i, step in enumerate(({"exit": 1}, {"die": 143})):
        if run([step]) == 0:
            fail("a failed run exited 0")
        if len(handoffs()) != i + 1 or not ping().get("failed"):
            fail("failed run %d: want %d handoffs and a latched fail ping" % (i, i + 1))
    send("ok")  # a fresh tick ping must not clear it
    if not ping().get("failed"):
        fail("a good tick ping cleared the repair-failed state")
    if run([{"say": "done\nSTATUS: fixed"}]) != 0 or ping().get("failed"):
        fail("a good run did not send repair-ok")


if __name__ == "__main__":
    {"repair-timeout": timeout, "repair-fail": failing}[sys.argv[1]]()
    print("ok: " + sys.argv[1])
