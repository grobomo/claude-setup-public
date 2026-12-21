#!/usr/bin/env python3
"""vps-both-down (#1843, plan rebuild-phase-7 X4): the third watcher alerts when main and VPS both stop.

Real modules/deadman/third-watcher-ping sends each heartbeat to tests/harness/fake-hosted-check
(local HTTP server, fake clock). Channel names and grace come from setup.json (the second-channel
choice is open). Phases: both ping (no alert); only the VPS stops (main pings: no alert); only
main stops (VPS pings: no alert); both stop: exactly one alert per channel, just after the grace;
a ping after that gives one recovered note. Env from run-scenario: HUB_CLOCK_FILE REPO HARNESS_DIR.
"""
import atexit, glob, json, os, shutil, subprocess, sys, tempfile, time, urllib.request

REPO, HD, CLOCK = os.environ["REPO"], os.environ["HARNESS_DIR"], os.environ["HUB_CLOCK_FILE"]
CFG = json.load(open(os.path.join(HD, "scenarios", "vps-both-down", "setup.json")))
GRACE, CHANNELS = CFG["grace_min"], CFG["channels"]
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
PORT_FILE, ALERTS, URL_FILE = (os.path.join(T, n) for n in ("port", "alerts", "url"))
srv = subprocess.Popen([os.path.join(HD, "fake-hosted-check"), "--clock-file", CLOCK, "--grace-min", str(GRACE),
                        "--alert-dir", ALERTS, "--channels", ",".join(CHANNELS), "--port-file", PORT_FILE])
atexit.register(srv.kill)


def fail(msg):
    print("FAIL: " + msg)
    sys.exit(1)


for _ in range(100):
    if os.path.exists(PORT_FILE):
        break
    time.sleep(0.05)
else:
    fail("fake-hosted-check did not start")
BASE = "http://127.0.0.1:%s/check-uuid" % open(PORT_FILE).read().strip()
open(URL_FILE, "w").write(BASE + "\n")
ENV = dict(os.environ, THIRD_WATCHER_URL_FILE=URL_FILE, THIRD_WATCHER_MAX_TIME="5")


def ping():  # what the tick of one host does
    subprocess.run([os.path.join(REPO, "modules", "deadman", "third-watcher-ping"), "ok"], env=ENV,
                   capture_output=True, check=False)


def now():
    return int(open(CLOCK).read())


def advance(minutes=1):
    open(CLOCK + ".tmp", "w").write("%d\n" % (now() + 60 * minutes))
    os.replace(CLOCK + ".tmp", CLOCK)


def status():  # also the vendor's timer tick
    return json.load(urllib.request.urlopen(BASE.rsplit("/", 1)[0] + "/status", timeout=5))


def notes(kind):
    return [len(glob.glob(os.path.join(ALERTS, c, kind + "-*.txt"))) for c in CHANNELS]


def phase(name, minutes, main, vps):
    for i in range(minutes):
        for who, on in (("main", main), ("vps", vps)):
            if on:
                ping()
        advance()
        status()
        if notes("alert") != [0] * len(CHANNELS):
            fail("alert while pings arrive (%s, minute %d)" % (name, i + 1))


phase("both ping", 30, True, True)
before = status()["pings"]
if before < 60:
    fail("fake check saw %d pings after 30 min of two hosts, want 60 (is the ping sent?)" % before)
phase("only the VPS stopped", 100, True, False)
phase("only main stopped", 100, False, True)
last = now()  # both stop here: the last ping was sent just before this minute's advance
last -= 60
first = None
for _ in range(GRACE + 60):
    status()
    age = (now() - last) // 60
    if first is None and notes("alert") != [0] * len(CHANNELS):
        first = age
    advance()
if first is None:
    fail("no alert on any channel after %d min without a ping" % (GRACE + 60))
if first != GRACE + 1:
    fail("first alert at %d min after the last ping, want %d (grace %d min)" % (first, GRACE + 1, GRACE))
if notes("alert") != [1] * len(CHANNELS):
    fail("alert files per channel %s, want one each on %s" % (notes("alert"), CHANNELS))
ping()
status()
if notes("recovered") != [1] * len(CHANNELS) or notes("alert") != [1] * len(CHANNELS):
    fail("after a ping: recovered %s alert %s, want one each" % (notes("recovered"), notes("alert")))
print("ok vps-both-down: no alert while one host pings; one alert on %s at minute %d (grace %d); one recovered"
      % (CHANNELS, first, GRACE))
