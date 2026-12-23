#!/usr/bin/env python3
"""Sensor resource-oom (#2277). usage: python3 -I tests/pain/test_sensor_resource_oom.py"""
import os, subprocess, sys, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "resource-oom")


def run(text=None, **env):
    e = {"PATH": os.environ.get("PATH", "/usr/bin:/bin")}
    with tempfile.TemporaryDirectory() as d:
        p = os.path.join(d, "meminfo")
        if text is not None:
            open(p, "w").write(text)
        e["PAIN_MEMINFO_FILE"] = p
        e.update(env)
        return subprocess.run([sys.executable, "-I", SENSOR, "case1"], env=e,
                              capture_output=True, text=True, timeout=30)


def mem(total, avail):
    return "MemTotal: %d kB\nMemFree: 1 kB\nMemAvailable: %d kB\nHugePages_Total: 0\n" % (total, avail)


class T(unittest.TestCase):
    def test_ok(self):
        self.assertEqual(run(mem(4000000, 2000000)).returncode, 0)

    def test_low_is_pain(self):
        r = run(mem(4000000, 53000))  # RCA 0031: 53 MB free
        self.assertEqual(r.returncode, 1)
        self.assertIn("low memory", r.stdout)

    def test_limit_env(self):
        self.assertEqual(run(mem(1000, 200), PAIN_MEM_MIN_PCT="30").returncode, 1)
        self.assertEqual(run(mem(1000, 200), PAIN_MEM_MIN_PCT="10").returncode, 0)

    def test_missing_file(self):
        self.assertEqual(run(None).returncode, 1)

    def test_bad_input(self):
        for t in ("", "garbage\n", "MemTotal: 1000 kB\n", "MemTotal: x kB\nMemAvailable: 5 kB\n",
                  mem(0, 0)):
            self.assertEqual(run(t).returncode, 1, t)

    def test_no_env(self):
        r = subprocess.run([sys.executable, "-I", SENSOR], env={}, capture_output=True, timeout=30)
        self.assertEqual(r.returncode, 1)

    def test_real_meminfo_parses(self):
        if os.path.exists("/proc/meminfo"):
            r = run(open("/proc/meminfo").read(), PAIN_MEM_MIN_PCT="0")
            self.assertEqual(r.returncode, 0, r.stdout)


if __name__ == "__main__":
    unittest.main()
