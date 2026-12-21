#!/usr/bin/env python3
"""Deadman scenarios (#1784, plan rebuild-phase-2 E4 and vps-stopped). File backend, fake clock.

usage: drive.py deadman-stopped-clock | vps-stopped     env: HUB_CLOCK_FILE REPO (from run-scenario)
Real scripts (deadman-ping, deadman-record, deadman-check) run as processes; time moves only
by writing the clock file. Exit 0 pass, 1 fail.
"""
import atexit, glob, os, shutil, subprocess, sys, tempfile

REPO = os.environ["REPO"]
D = os.path.join(REPO, "modules", "deadman")
CLOCK = os.environ["HUB_CLOCK_FILE"]
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
VPS, MAIN, CH1, CH2 = (os.path.join(T, n) for n in ("vps", "main", "ch1", "ch2"))
ENV = dict(os.environ, DEADMAN_CLOCK_FILE=CLOCK, DEADMAN_DIR=VPS, DEADMAN_CHANNELS="file:%s,file:%s" % (CH1, CH2),
           DEADMAN_SEND_CMD="env DEADMAN_DIR=%s %s/deadman-record" % (VPS, D),
           DEADMAN_PUSH_CMD="env DEADMAN_DIR=%s %s/deadman-record" % (MAIN, D), PYTHONPATH="")


def fail(msg):
    print("FAIL: " + msg)
    sys.exit(1)


def run(script, *args, env=None):
    return subprocess.run(["python3", "-I", os.path.join(D, script)] + list(args), env=env or ENV,
                          capture_output=True, text=True).returncode


def now():
    return int(open(CLOCK).read())


def advance(minutes):
    tmp = CLOCK + ".tmp"
    open(tmp, "w").write("%d\n" % (now() + 60 * minutes))
    os.replace(tmp, CLOCK)


def files(kind):
    return [len(glob.glob(os.path.join(c, kind + "-*.txt"))) for c in (CH1, CH2)]


def stopped_clock():
    for _ in range(31):  # a ping each minute for 30 min
        run("deadman-ping", "ok"), run("deadman-check")
        advance(1)
    last = now() - 60  # the time of the last ping
    first = None
    while now() - last <= 90 * 60:
        run("deadman-check")
        age = (now() - last) // 60
        if first is None and files("alert") != [0, 0]:
            first = age
        advance(1)
    if first != 36:
        fail("first alert at %s min after the last ping, want 36 (older than 35 min)" % first)
    if files("alert") != [1, 1]:
        fail("alert files per channel %s, want [1, 1] after 90 min" % files("alert"))
    run("deadman-ping", "ok"), run("deadman-check"), run("deadman-check")
    if files("recovered") != [1, 1] or files("alert") != [1, 1]:
        fail("after a good ping: recovered %s alert %s, want one each" % (files("recovered"), files("alert")))
    print("ok deadman-stopped-clock: alert at minute %d, once per channel, one recovered note" % first)


def vps_stopped():
    ping_env = dict(ENV, DEADMAN_DIR=MAIN)
    for _ in range(31):  # the VPS check runs each minute and pushes vps-ok to the main host
        run("deadman-ping", "ok"), run("deadman-check")
        if run("deadman-ping", "vps-alive", env=ping_env) != 0:
            fail("vps-alive failed while the check is running")
        advance(1)
    last = now() - 60
    for _ in range(40):  # the VPS stops: no more check runs
        age = (now() - last) // 60
        rc = run("deadman-ping", "vps-alive", env=ping_env)
        if (age <= 35) != (rc == 0):
            fail("vps-alive rc=%d at %d min after the last push, want ok only up to 35" % (rc, age))
        advance(1)
    print("ok vps-stopped: vps-alive fails from 36 min after the last push")


{"deadman-stopped-clock": stopped_clock, "vps-stopped": vps_stopped}[sys.argv[1]]()
