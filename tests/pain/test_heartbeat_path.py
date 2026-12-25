#!/usr/bin/env python3
"""Heartbeat readers use the .heartbeat file fill-pain-inputs touches
(#3126, part of #1728): verify.heartbeat_path, input_env,
write-pain-readings and run-pain-detectors.
usage: python3 -I tests/pain/test_heartbeat_path.py
"""
import json, os, shutil, subprocess, sys, tempfile, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "pain"))
import rewards, verify  # noqa: E402

WRITE = os.path.join(ROOT, "tools", "write-pain-readings")
DETECT = os.path.join(ROOT, "tools", "run-pain-detectors")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors",
                      "producer-heartbeat")


class HeartbeatPath(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.inp = os.path.join(self.tmp.name, "inputs")
        os.mkdir(self.inp)
        self.hb = os.path.join(self.inp, ".heartbeat")
        open(self.hb, "w").close()
        self.old = os.environ.pop("PAIN_HEARTBEAT_FILE", None)

    def tearDown(self):
        if self.old is not None:
            os.environ["PAIN_HEARTBEAT_FILE"] = self.old
        self.tmp.cleanup()

    def env(self, **kw):
        e = {"PATH": os.environ["PATH"], "PAIN_INPUTS_DIR": self.inp,
             "PAIN_REWARDS_DIR": os.path.join(self.tmp.name, "rw")}
        e.update(kw)
        return e

    def put(self, name, obj):
        with open(os.path.join(self.inp, name), "w") as f:
            json.dump(obj, f)

    def write_readings(self, env):
        self.put("bad-post", [])
        self.put("state-mismatch-board", {"task_line": "", "cards": []})
        self.put("state-mismatch-hub-tasks", {"tasks": []})
        subprocess.run([sys.executable, "-I", WRITE], env=env,
                       capture_output=True, text=True)
        return rewards.read_reading("producer-heartbeat",
                                    env["PAIN_REWARDS_DIR"])

    def test_a_unset_gives_dot_heartbeat_and_clean(self):
        add, why = verify.input_env("producer-heartbeat", self.inp)
        self.assertIsNone(why)
        self.assertEqual(add["PAIN_HEARTBEAT_FILE"], self.hb)
        d = self.write_readings(self.env())
        self.assertEqual(d["verdict"], "clean")

    def test_b_old_heartbeat_is_pain(self):
        t = time.time() - 3600
        os.utime(self.hb, (t, t))
        d = self.write_readings(self.env())
        self.assertEqual(d["verdict"], "pain")

    def test_c_detectors_run_heartbeat_sensor(self):
        sdir = os.path.join(self.tmp.name, "sensors")
        os.mkdir(sdir)
        shutil.copy(SENSOR, sdir)
        r = subprocess.run([sys.executable, "-I", DETECT],
                           env=self.env(PAIN_SENSOR_DIR=sdir),
                           capture_output=True, text=True)
        self.assertNotIn("skip", r.stderr)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_d_env_var_wins(self):
        other = os.path.join(self.tmp.name, "other-stamp")
        open(other, "w").close()
        os.environ["PAIN_HEARTBEAT_FILE"] = other
        self.assertEqual(verify.heartbeat_path(self.inp), other)
        add, _ = verify.input_env("producer-heartbeat", self.inp)
        self.assertEqual(add["PAIN_HEARTBEAT_FILE"], other)
        os.remove(self.hb)  # only the env path exists: still clean
        d = self.write_readings(self.env(PAIN_HEARTBEAT_FILE=other))
        self.assertEqual(d["verdict"], "clean")


if __name__ == "__main__":
    unittest.main()
