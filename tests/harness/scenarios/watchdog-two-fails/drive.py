#!/usr/bin/env python3
"""Watchdog scenarios (#1788, plan rebuild-phase-2 E5 and E6). Fake clock, fake repair.

usage: drive.py watchdog-two-fails | watchdog-lock    env: HUB_CLOCK_FILE REPO (run-scenario)
The real watchdog.py, start-repair and deadman-ping run as processes. The fake repair
start command logs one line; deadman-ping sends to the real deadman-record (file).
"""
import atexit, fcntl, json, os, shutil, subprocess, sys, tempfile

REPO = os.environ["REPO"]
W = os.path.join(REPO, "modules", "watchdog")
CLOCK = os.environ["HUB_CLOCK_FILE"]
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
CHECKS, STATE, DM = (os.path.join(T, n) for n in ("checks", "state", "deadman"))
for d in (CHECKS, STATE, DM):
    os.mkdir(d)
FAULT, LOG = os.path.join(T, "fault"), os.path.join(T, "starts.log")
chk = os.path.join(CHECKS, "seeded")
open(chk, "w").write('#!/bin/sh\n[ -e "%s" ] && { echo "seeded fault"; exit 1; }\necho ok\n' % FAULT)
os.chmod(chk, 0o755)
ENV = dict(os.environ, WATCHDOG_CHECKS=CHECKS, WATCHDOG_STATE=STATE, PYTHONPATH="",
           REPAIR_START_CMD="sh -c 'echo start >> %s'" % LOG,
           DEADMAN_SEND_CMD="env DEADMAN_DIR=%s %s/deadman/deadman-record" % (DM, os.path.dirname(W)))


def fail(msg):
    print("FAIL: " + msg)
    sys.exit(1)


def watchdog():
    subprocess.run(["python3", "-I", os.path.join(W, "watchdog.py")], env=ENV, capture_output=True)


def fault(on):
    if on:
        open(FAULT, "w").close()
    elif os.path.exists(FAULT):
        os.remove(FAULT)


def starts():
    return len(open(LOG).read().split()) if os.path.exists(LOG) else 0


def latched():
    p = os.path.join(DM, "ping.json")
    return os.path.exists(p) and json.load(open(p)).get("failed")


def advance(minutes):
    t = int(open(CLOCK).read()) + 60 * minutes
    open(CLOCK + ".tmp", "w").write("%d\n" % t)
    os.replace(CLOCK + ".tmp", CLOCK)


def two_fails():
    fault(True)
    watchdog()
    if starts() != 0:
        fail("one failure started a repair")
    advance(5); watchdog()
    if starts() != 1:
        fail("two failures gave %d starts, want 1" % starts())
    fault(False); advance(5); watchdog()
    fault(True); advance(5); watchdog()
    if starts() != 1:
        fail("a pass did not reset the counter (%d starts)" % starts())
    for _ in range(4):  # four more pairs, same fake day: 5 pairs in all
        advance(5); watchdog(); fault(False); advance(5); watchdog(); fault(True); advance(5); watchdog()
    if starts() != 4:
        fail("five failure pairs in a day gave %d starts, want 4 (cap)" % starts())
    if not latched():
        fail("the capped pair sent no deadman fail ping")
    advance(24 * 60); watchdog()
    if starts() != 5:
        fail("a new day did not lift the cap (%d starts)" % starts())


def lock():
    holder = open(os.path.join(STATE, "repair.lock"), "a")  # the fake repair run holds the lock
    fcntl.flock(holder, fcntl.LOCK_EX | fcntl.LOCK_NB)
    advance(0)
    fault(True)
    for _ in range(6):  # three failure pairs during the run
        watchdog(); advance(5)
    if starts() != 0:
        fail("%d starts while a run held the lock, want 0" % starts())
    holder.close()  # the run ends
    watchdog(); watchdog()
    if starts() != 1:
        fail("after the run ended: %d starts, want 1" % starts())


if __name__ == "__main__":
    {"watchdog-two-fails": two_fails, "watchdog-lock": lock}[sys.argv[1]]()
    print("ok: " + sys.argv[1])
