#!/usr/bin/env python3
"""Chain seal file + chain-unsealed sensor (#3255, part of #1728).
usage: python3 -I tests/pain/test_chain_unsealed.py
lsattr is stubbed via PATH; nothing touches the real chain."""
import json, os, subprocess, sys, tempfile, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
PAIN = os.path.join(HERE, "..", "..", "modules", "pain")
TICK = os.path.join(PAIN, "scorer", "tick.py")
SENSOR = os.path.join(PAIN, "sensors", "chain-unsealed")
SEALED = "-----a--------e------- x"
UNSEALED = "--------------e------- x"


class T(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.d = td.name
        self.rw = os.path.join(self.d, "rewards"); os.mkdir(self.rw)
        self.seal = os.path.join(self.rw, "seal.json")
        self.prs = os.path.join(self.d, "prs.json")
        json.dump([], open(self.prs, "w"))

    def tick(self, out, extra=()):
        b = os.path.join(self.d, "bin"); os.makedirs(b, exist_ok=True)
        f = os.path.join(b, "lsattr")
        open(f, "w").write("#!/bin/sh\necho '%s'\n" % out)
        os.chmod(f, 0o755)
        env = dict(os.environ, PATH=b + ":" + os.environ["PATH"])
        return subprocess.run([sys.executable, "-I", TICK, "--state", self.d,
                               "--prs", self.prs, "--inbox", self.d,
                               "--rewards", self.rw, *extra],
                              capture_output=True, text=True, env=env)

    def read(self):
        return json.load(open(self.seal))

    def sensor(self, data=None, **env):
        if data is not None:
            json.dump(data, open(self.seal, "w"))
        e = dict(os.environ, PAIN_SEAL_FILE=self.seal, **env)
        return subprocess.run([sys.executable, "-I", SENSOR], env=e,
                              capture_output=True, text=True).returncode

    # tick.py writes the file
    def test_tick_writes_sealed(self):
        self.assertEqual(self.tick(SEALED).returncode, 0)
        d = self.read()
        self.assertEqual((d["state"], d["since"]), ("sealed", None))
        self.assertLess(abs(time.time() - d["ts"]), 60)
        self.assertEqual(os.stat(self.seal).st_mode & 0o777, 0o644)

    def test_tick_keeps_first_unsealed_time(self):
        self.tick(UNSEALED)
        first = self.read()["since"]
        self.assertIsNotNone(first)
        d = self.read(); d["since"] = first - 1000
        json.dump(d, open(self.seal, "w"))
        self.tick(UNSEALED)
        self.assertEqual(self.read()["since"], first - 1000)

    def test_tick_resets_since_after_seal(self):
        json.dump({"state": "unsealed", "ts": 1, "since": 1},
                  open(self.seal, "w"))
        self.tick(SEALED)
        self.tick(UNSEALED)
        self.assertGreater(self.read()["since"], 1000)

    def test_tick_bad_old_file_starts_fresh(self):
        open(self.seal, "w").write("not json")
        self.tick(UNSEALED)
        self.assertGreater(self.read()["since"], 1000)

    def test_no_rewards_no_file(self):
        subprocess.run([sys.executable, "-I", TICK, "--state", self.d,
                        "--prs", self.prs, "--inbox", self.d],
                       capture_output=True, text=True)
        self.assertFalse(os.path.exists(self.seal))

    def test_broken_chain_no_seal(self):
        open(os.path.join(self.d, "chain-0001.log"), "w").write("garbage\n")
        self.assertEqual(self.tick(SEALED).returncode, 1)
        self.assertFalse(os.path.exists(self.seal))

    # sensor
    def test_sensor_sealed(self):
        self.assertEqual(self.sensor({"state": "sealed", "ts": time.time(),
                                      "since": None}), 0)

    def test_sensor_unsealed_recent(self):
        n = time.time()
        self.assertEqual(self.sensor({"state": "unsealed", "ts": n,
                                      "since": n - 3600}), 0)

    def test_sensor_unsealed_over_2_days(self):
        n = time.time()
        self.assertEqual(self.sensor({"state": "unsealed", "ts": n,
                                      "since": n - 49 * 3600}), 1)

    def test_sensor_missing(self):
        self.assertEqual(self.sensor(), 1)

    def test_sensor_no_env(self):
        e = {k: v for k, v in os.environ.items() if k != "PAIN_SEAL_FILE"}
        r = subprocess.run([sys.executable, "-I", SENSOR], env=e)
        self.assertEqual(r.returncode, 1)

    def test_sensor_stale(self):
        self.assertEqual(self.sensor({"state": "sealed",
                                      "ts": time.time() - 4 * 3600,
                                      "since": None}), 1)

    def test_sensor_future(self):
        self.assertEqual(self.sensor({"state": "sealed",
                                      "ts": time.time() + 3600,
                                      "since": None}), 1)

    def test_sensor_bad(self):
        for d in ([], {"state": "sealed"}, {"state": "odd", "ts": time.time()},
                  {"state": "unsealed", "ts": time.time(), "since": None}):
            self.assertEqual(self.sensor(d), 1, d)

    def test_end_to_end(self):
        self.tick(SEALED)
        self.assertEqual(self.sensor(), 0)
        self.tick(UNSEALED)
        self.assertEqual(self.sensor(), 0)
        self.assertEqual(self.sensor(PAIN_SEAL_MAX_UNSEALED_H="0"), 1)


if __name__ == "__main__":
    unittest.main()
