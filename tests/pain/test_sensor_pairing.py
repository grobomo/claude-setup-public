#!/usr/bin/env python3
"""Catalog kinds and sensor files stay paired (#2292, part of #1728).
usage: python3 -I tests/pain/test_sensor_pairing.py

Fails when a file in modules/pain/sensors/ is named by no kind's "sensor"
field and is not in UNPAIRED (with a reason), or when a named sensor is
missing or not executable. Also: verify.check on a newly paired kind must
decide (closed or diagnosing), never "waiting".
"""
import json, os, sys, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
PAIN = os.path.join(ROOT, "modules", "pain")
SENSORS = os.path.join(PAIN, "sensors")
sys.path.insert(0, PAIN)
import verify  # noqa: E402

# Sensor files no kind names. A kind has one sensor field, so a second
# sensor for an already paired kind waits here until the catalog can
# hold more than one (or the kind gets split).
UNPAIRED = {
    "master-log-health": "no catalog kind master_log_health yet (#2903)",
    "worker-pr-stale": "serves past_due (RCA 0032), which uses past-due",
    "worker-unsaved": "serves unsaved_work (RCA 0028), which uses unsaved-work",
}


def load(path=os.path.join(PAIN, "catalog.json")):
    with open(path) as f:
        return json.load(f)


def problems(cat, sensor_dir=SENSORS, unpaired=UNPAIRED):
    out = []
    named = {}
    for kind, row in sorted(cat["kinds"].items()):
        s = row.get("sensor")
        if s is None:
            continue
        named[s] = kind
        p = os.path.join(sensor_dir, s)
        if not os.path.isfile(p):
            out.append("%s: sensor %s does not exist" % (kind, s))
        elif not os.access(p, os.X_OK):
            out.append("%s: sensor %s is not executable" % (kind, s))
    for f in sorted(os.listdir(sensor_dir)):
        if f == "README.md":  # docs, not a sensor (#2454)
            continue
        if f in named and f in unpaired:
            out.append("%s: named by %s, drop it from UNPAIRED" % (f, named[f]))
        elif f not in named and f not in unpaired:
            out.append("%s: no kind names it; pair it or add it to UNPAIRED" % f)
    for f in sorted(set(unpaired) - set(os.listdir(sensor_dir))):
        out.append("%s: in UNPAIRED but no such file" % f)
    return out


class Pairing(unittest.TestCase):
    def test_main_is_paired(self):
        self.assertEqual(problems(load()), [])

    def test_unpaired_have_reasons(self):
        for f, why in UNPAIRED.items():
            self.assertTrue(why.strip(), f)

    def test_a_null_field_fails(self):
        cat = load()
        cat["kinds"]["main_red"]["sensor"] = None
        self.assertEqual(problems(cat), ["main-red: no kind names it; pair it or add it to UNPAIRED"])

    def test_missing_sensor_fails(self):
        cat = load()
        cat["kinds"]["main_red"]["sensor"] = "no-such-sensor"
        self.assertIn("main_red: sensor no-such-sensor does not exist", problems(cat))

    def test_verify_decides_for_a_newly_paired_kind(self):
        # ci_failing was null before #2292 (verify said "waiting").
        row = load()["kinds"]["ci_failing"]
        calls = []
        def post(path, body):
            calls.append(path)
            return 200, {}
        env = {k: v for k, v in os.environ.items() if not k.startswith("PAIN_")}
        old = dict(os.environ)
        os.environ.clear(); os.environ.update(env)
        try:
            r = verify.check(post, {"id": "c1"}, row, sensor_dir=SENSORS)
        finally:
            os.environ.clear(); os.environ.update(old)
        self.assertIn(r, ("closed", "diagnosing"))
        self.assertEqual(len(calls), 1)


if __name__ == "__main__":
    unittest.main()
