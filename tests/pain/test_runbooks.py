#!/usr/bin/env python3
"""Pain runbooks, allow-list and sensor re-check on the hub stub (#1785).
usage: python3 -I tests/pain/test_runbooks.py
"""
import json, os, shutil, signal, socket, stat, subprocess, sys, tempfile, threading, time, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
STUB = os.path.join(ROOT, "modules", "hub", "stub", "hub-stub.py")
PAIN = os.path.join(ROOT, "modules", "pain")
sys.path.insert(0, os.path.join(ROOT, "tests", "harness"))
sys.path.insert(0, PAIN)
import hubclient, responder, verify  # noqa: E402
os.environ.setdefault("HUB_AGENT_TOKEN", "pain.responder")  # test hub token (#1992)

CAT = json.load(open(os.path.join(PAIN, "catalog.json")))
NAMES = ["retry-task", "restart-unit", "resync-from-hub", "requeue-review", "freeze-merges", "restore-handoff",
         "slow-down", "diagnose-only", "route-now"]
SLOW = """#!/bin/sh
echo "start $1" >> "%(log)s"
if [ -e "%(slow)s" ]; then rm -f "%(slow)s"; sleep 30; fi
echo "end $1" >> "%(log)s"
"""


def script(path, text):
    with open(path, "w") as f:
        f.write(text)
    os.chmod(path, 0o755)


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        t = self.tmp
        self.sock, self.ctl, self.bin = [os.path.join(t, n) for n in ("hub.sock", "ctl", "bin")]
        self.sensors, self.rb, self.log = os.path.join(t, "sensors"), os.path.join(t, "rb"), os.path.join(t, "runs.log")
        for d in (self.bin, self.sensors, self.rb):
            os.mkdir(d)
        script(os.path.join(self.bin, "systemctl"), '#!/bin/sh\necho "$@" >> "%s/systemctl.log"\n' % t)
        self.env = dict(os.environ, PAIN_HUB_SOCKET=self.sock, PAIN_CTL_DIR=self.ctl, PAIN_SPOOL_DIR=os.path.join(t, "spool"),
                        PATH=self.bin + ":" + os.environ["PATH"], PAIN_SENSOR_DIR=self.sensors,
                        PAIN_ROUTE_NOW_WAIT_S="0", PAIN_IDLE_FILE=os.path.join(t, "idle.json"))
        env = {k: v for k, v in os.environ.items() if k != "HUB_CLOCK_FILE"}
        self.stub = subprocess.Popen([sys.executable, "-I", STUB, "--socket", self.sock, "--test-mode"], env=env)
        for _ in range(100):
            s = socket.socket(socket.AF_UNIX)
            try:
                s.connect(self.sock)
                break
            except OSError:
                threading.Event().wait(0.1)
            finally:
                s.close()
        self.procs = []

    def tearDown(self):
        for p in self.procs + [self.stub]:
            if p.poll() is None:
                p.kill()
            p.wait()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def hub(self, method, path, body=None):
        return hubclient.call(self.sock, method, path, body, token="sync.check")

    def raise_(self, subjects=("card 12",), kind="state_mismatch"):
        for s in subjects:
            st, c = self.hub("POST", "/pain", {"kind": kind, "text": "x", "source": "sync.check", "subject": s, "fingerprint": "fp-" + kind})
            self.assertEqual(st, 201)
        return c

    def cases(self):
        return self.hub("GET", "/cases")[1]["cases"]

    def catalog(self, sensor):
        cat = json.loads(json.dumps(CAT))
        cat["kinds"]["state_mismatch"]["sensor"] = sensor
        p = os.path.join(self.tmp, "catalog.json")
        with open(p, "w") as f:
            json.dump(cat, f)
        return p

    def resp(self, **kw):
        os.environ.update(PAIN_HUB_SOCKET=self.sock, PAIN_SPOOL_DIR=self.env["PAIN_SPOOL_DIR"], PAIN_SENSOR_DIR=self.sensors)
        return responder.Responder(self.sock, **kw)

    def snapshot(self):
        files = {}
        for d, _, fs in os.walk(self.ctl):
            for f in fs:
                files[os.path.join(d, f)] = open(os.path.join(d, f)).read()
        tasks = sorted(t["title"] for t in self.hub("GET", "/tasks")[1]["tasks"])
        sc = os.path.join(self.tmp, "systemctl.log")
        return files, tasks, open(sc).read() if os.path.exists(sc) else ""


class Runbooks(Base):
    def run_rb(self, name, case_id):
        p = subprocess.run([os.path.join(PAIN, "runbooks", name), case_id], env=self.env, capture_output=True, text=True, timeout=30)
        return p.returncode

    def test_each_runbook_twice_gives_the_same_result(self):
        self.hub("POST", "/journal", {"task": "t-1", "type": "handoff", "body": {"text": "old"}})
        self.hub("POST", "/journal", {"task": "t-1", "type": "handoff", "body": {"text": "new plan"}})
        c = self.raise_(("t-1", "claude-hub.service", "card 12"))
        for name in NAMES:
            first = (self.run_rb(name, c["id"]), self.snapshot())
            second = (self.run_rb(name, c["id"]), self.snapshot())
            self.assertEqual(first, second, name)
            # restore-handoff reports 4 here: "card 12" has no handoff; the others succeed
            self.assertEqual(first[0], 4 if name == "restore-handoff" else 0, name)
        with open(os.path.join(self.ctl, "handoff", "t-1.md")) as f:
            self.assertEqual(f.read(), "new plan")  # the newest handoff entry wins
        self.assertTrue(os.path.exists(os.path.join(self.ctl, "merges.frozen")))
        titles = self.snapshot()[1]
        self.assertEqual(len(titles), 6)  # 3 subjects x (retry, review), twice each -> still 6

    def test_route_now_twice_one_request_with_the_case_id(self):
        c = self.raise_(("workers",), kind="idle_with_work")
        for _ in range(2):
            self.assertEqual(self.run_rb("route-now", c["id"]), 0)
        self.assertEqual([n for n in os.listdir(self.ctl) if "route-now" in n], ["route-now.req"])
        with open(os.path.join(self.ctl, "route-now.req")) as f:
            self.assertIn(c["id"], f.read())

    def test_route_now_waits_for_done_then_fresh_idle_input_or_cap(self):
        c = self.raise_(("workers",), kind="idle_with_work")
        env = dict(self.env, PAIN_ROUTE_NOW_WAIT_S="20", PAIN_ROUTE_NOW_POLL_S="0.1")
        p = subprocess.Popen([os.path.join(PAIN, "runbooks", "route-now"), c["id"]], env=env)
        self.procs.append(p)
        req = os.path.join(self.ctl, "route-now.req")
        for _ in range(100):
            if os.path.exists(req):
                break
            time.sleep(0.1)
        time.sleep(0.3)
        with open(os.path.join(self.ctl, "route-now.done"), "w") as f:
            f.write("x\n")  # the pass ran, but the idle input is not newer yet
        time.sleep(0.5)
        self.assertIsNone(p.poll())
        time.sleep(0.05)
        with open(self.env["PAIN_IDLE_FILE"], "w") as f:
            f.write("{}\n")
        self.assertEqual(p.wait(timeout=10), 0)
        t0 = time.time()  # cap: no done stamp newer than a new request -> returns at the cap
        env["PAIN_ROUTE_NOW_WAIT_S"] = "1"
        self.assertEqual(subprocess.run([os.path.join(PAIN, "runbooks", "route-now"), c["id"]], env=env, timeout=10).returncode, 0)
        self.assertGreaterEqual(time.time() - t0, 1)

    def test_restore_handoff_from_journal_fixture_and_without_one(self):
        c = self.raise_(("t-9",), kind="handoff_missing")
        self.assertEqual(self.run_rb("restore-handoff", c["id"]), 4)  # no entry: sensor will say not cleared
        self.hub("POST", "/journal", {"task": "t-9", "type": "note", "body": {"text": "not a handoff"}})
        self.assertEqual(self.run_rb("restore-handoff", c["id"]), 4)
        self.hub("POST", "/journal", {"task": "t-9", "type": "handoff", "body": {"text": "resume at step 3"}})
        self.assertEqual(self.run_rb("restore-handoff", c["id"]), 0)
        with open(os.path.join(self.ctl, "handoff", "t-9.md")) as f:
            self.assertEqual(f.read(), "resume at step 3")

    def test_restore_handoff_reads_the_runner_entry_shape(self):
        # the body outcome.finish() posts: run_id, status, summary, no text (#3004)
        c = self.raise_(("t-7",), kind="handoff_missing")
        self.hub("POST", "/journal", {"task": "t-7", "type": "handoff",
                                      "body": {"run_id": "r-1", "status": "continue", "summary": "tests pass; push next"}})
        self.assertEqual(self.run_rb("restore-handoff", c["id"]), 0)
        with open(os.path.join(self.ctl, "handoff", "t-7.md")) as f:
            got = f.read()
        self.assertIn("tests pass; push next", got)
        self.assertIn("continue", got)
        # newest entry has neither summary nor text: counts as missing
        self.hub("POST", "/journal", {"task": "t-7", "type": "handoff", "body": {"run_id": "r-2", "status": "continue"}})
        self.assertEqual(self.run_rb("restore-handoff", c["id"]), 4)

    def test_unsafe_unit_and_unknown_case_are_refused(self):
        c = self.raise_(("evil.service; rm -rf x", "--user"))
        self.assertEqual(self.run_rb("restart-unit", c["id"]), 2)
        self.assertEqual(self.snapshot()[2], "")
        self.assertEqual(self.run_rb("freeze-merges", "c-none"), 2)

    def test_restart_unit_writes_one_request_per_unit_and_never_calls_systemctl(self):
        c = self.raise_(("pain-x.service", "evil.service; rm -rf x", "b.timer"))
        for _ in range(2):
            self.assertEqual(self.run_rb("restart-unit", c["id"]), 0)
        self.assertEqual(sorted(os.listdir(os.path.join(self.ctl, "restart"))), ["b.timer.req", "pain-x.service.req"])
        self.assertEqual(self.snapshot()[2], "")  # the system unit has no user manager: no systemctl at all
        with open(os.path.join(self.ctl, "restart", "b.timer.req")) as f:
            self.assertEqual(f.read(), "case %s\n" % c["id"])

    def test_no_systemctl_in_runbook_code(self):
        with open(os.path.join(PAIN, "runbook.py")) as f:
            code = "".join(f.read().split('"""')[2::2])  # outside the docstrings
        self.assertNotIn("systemctl", code)
        self.assertNotIn("subprocess", code)

    def test_allowlist_matches_catalog_and_scripts(self):
        allow = responder.read_allowlist(os.path.join(PAIN, "allowlist.txt"))
        self.assertEqual(allow, set(CAT["runbooks"]))
        self.assertEqual(allow, set(NAMES))
        for n in NAMES:
            self.assertTrue(os.stat(os.path.join(PAIN, "runbooks", n)).st_mode & stat.S_IXUSR, n)


class Verify(Base):
    def setup_fake(self, sensor_exit):
        for n in CAT["runbooks"]:
            script(os.path.join(self.rb, n), SLOW % {"log": self.log, "slow": os.path.join(self.tmp, "slow")})
        if sensor_exit is not None:
            script(os.path.join(self.sensors, "fake-sensor"), "#!/bin/sh\nexit %d\n" % sensor_exit)

    def state_after_scan(self, sensor_exit, sensor="fake-sensor"):
        self.setup_fake(sensor_exit)
        self.raise_()
        self.resp(catalog=self.catalog(sensor), runbook_dir=self.rb).scan()
        return self.cases()[0]["state"]

    def test_sensor_that_clears_closes_the_case(self):
        self.assertEqual(self.state_after_scan(0), "closed")

    def test_sensor_that_does_not_clear_moves_to_diagnosing(self):
        self.assertEqual(self.state_after_scan(1), "diagnosing")

    def test_missing_sensor_file_is_not_cleared(self):
        self.assertEqual(self.state_after_scan(None), "diagnosing")

    def test_failed_runbook_with_clearing_sensor_still_closes(self):
        self.setup_fake(0)
        script(os.path.join(self.rb, "resync-from-hub"), "#!/bin/sh\nexit 1\n")
        self.raise_()
        self.resp(catalog=self.catalog("fake-sensor"), runbook_dir=self.rb).scan()
        self.assertEqual(self.cases()[0]["state"], "closed")  # the sensor decides, not the exit code

    def test_kind_without_sensor_waits_in_verifying(self):
        self.assertEqual(self.state_after_scan(0, sensor=None), "verifying")

    def quiet_scan(self, sensor, kind="state_mismatch", age=0, cat=True):
        """Case in verifying; the scan clock is `age` s after its last_ts."""
        self.setup_fake(0)
        self.raise_(kind=kind)
        cp = self.catalog(sensor)
        r = self.resp(catalog=cp, runbook_dir=self.rb)
        r.scan()
        c = self.cases()[0]
        self.assertEqual(c["state"], "verifying" if sensor is None else "closed")
        if sensor is not None:
            return c
        if not cat:
            r.cat["kinds"].pop(kind, None)
        r.clock = lambda: (c.get("last_ts") or c["opened_at"]) + age
        r.scan()
        return self.cases()[0]

    def test_quiet_sensorless_case_is_closed_naming_the_window(self):
        c = self.quiet_scan(None, age=verify.PAIN_QUIET_CLOSE_S + 1)
        self.assertEqual(c["state"], "closed")
        evs = self.hub("GET", "/events?after=0")[1]["events"]
        self.assertIn("quiet window", json.dumps([e for e in evs if "resolution" in json.dumps(e)]))

    def test_quiet_case_of_kind_not_in_catalog_is_closed(self):
        c = self.quiet_scan(None, age=verify.PAIN_QUIET_CLOSE_S + 1, cat=False)
        self.assertEqual(c["state"], "closed")

    def test_sensorless_case_with_a_recent_last_ts_stays_verifying(self):
        c = self.quiet_scan(None, age=verify.PAIN_QUIET_CLOSE_S - 60)
        self.assertEqual(c["state"], "verifying")

    def test_quiet_path_never_closes_a_kind_with_a_sensor(self):
        row = {"sensor": "fake-sensor"}
        post = lambda path, body: self.fail("closed")
        case = {"id": "c1", "state": "verifying", "last_ts": 0}
        self.assertEqual(verify.quiet_close(post, case, row, now=10 ** 9), "waiting")

    def test_quiet_default_is_under_an_hour(self):
        self.assertLess(verify.PAIN_QUIET_CLOSE_S, 3600)

    def test_runbook_outside_allowlist_is_refused(self):
        self.setup_fake(0)
        al = os.path.join(self.tmp, "allow.txt")
        with open(al, "w") as f:
            f.write("# only this\nfreeze-merges\n")
        self.raise_()
        self.resp(catalog=self.catalog("fake-sensor"), runbook_dir=self.rb, allowlist=al).scan()
        self.assertEqual(self.cases()[0]["state"], "diagnosing")
        self.assertFalse(os.path.exists(self.log))  # never ran
        spooled = [os.path.join(d, f) for d, _, fs in os.walk(self.env["PAIN_SPOOL_DIR"]) for f in fs]
        got = ""
        for sp in spooled:
            with open(sp) as f:
                got += f.read()
        self.assertIn("runbook_denied", got)

    def test_kill_9_mid_runbook_finishes_once_and_closes(self):
        self.setup_fake(0)
        open(os.path.join(self.tmp, "slow"), "w").close()
        self.raise_()
        cat = self.catalog("fake-sensor")
        code = ("import sys; sys.path.insert(0, %r); import responder; responder.Responder(%r, 'r1', catalog=%r, runbook_dir=%r).run(once=True)"
                % (PAIN, self.sock, cat, self.rb))
        p = subprocess.Popen([sys.executable, "-c", code], env=self.env, start_new_session=True, stderr=subprocess.DEVNULL)
        for _ in range(100):
            if os.path.exists(self.log):
                break
            time.sleep(0.1)
        os.killpg(p.pid, signal.SIGKILL)
        p.wait()
        self.assertEqual(self.cases()[0]["state"], "runbook")
        hubclient.call(self.sock, "POST", "/_test/advance", {"seconds": responder.CASE_TTL + 1})
        self.resp(catalog=cat, runbook_dir=self.rb).scan()
        [c] = self.cases()
        self.assertEqual((c["state"], c["attempts"]), ("closed", 1))
        self.assertEqual(open(self.log).read().split("\n").count("end " + c["id"]), 1)


class ApplyRestarts(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.req, self.done, self.bin = [os.path.join(self.tmp, n) for n in ("req", "done", "bin")]
        os.mkdir(self.req)
        os.mkdir(self.bin)
        script(os.path.join(self.bin, "systemctl"), '#!/bin/sh\necho "$@" >> "%s/log"\n' % self.tmp)
        self.env = dict(os.environ, PAIN_RESTART_DIR=self.req, PAIN_RESTART_DONE=self.done, PATH=self.bin + ":" + os.environ["PATH"])

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def run_job(self):
        p = subprocess.run([sys.executable, "-I", os.path.join(PAIN, "apply_restarts.py")], env=self.env, capture_output=True, text=True, timeout=30)
        self.assertEqual(p.returncode, 0, p.stderr)
        log = os.path.join(self.tmp, "log")
        return open(log).read().splitlines() if os.path.exists(log) else []

    def test_restarts_only_valid_names_once_until_requested_again(self):
        for n in ("a.service.req", "b.timer.req", "evil.service;rm.req", "--user.req", "c.service", "d.txt.req"):
            open(os.path.join(self.req, n), "w").close()
        two = ["--user try-restart a.service", "--user try-restart b.timer"]
        self.assertEqual(self.run_job(), two)
        self.assertEqual(self.run_job(), two)  # second run: no new lines
        p = os.path.join(self.req, "a.service.req")
        st = os.stat(p)
        os.utime(p, ns=(st.st_atime_ns, st.st_mtime_ns + 10**9))  # asked again
        self.assertEqual(self.run_job()[2:], ["--user try-restart a.service"])

    def test_missing_request_dir_is_fine(self):
        shutil.rmtree(self.req)
        self.assertEqual(self.run_job(), [])


if __name__ == "__main__":
    unittest.main(verbosity=1)
