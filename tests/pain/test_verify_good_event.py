"""#3091: verify.check writes one good.case.closed line per real close."""
import json, os, shutil, stat, subprocess, sys, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "pain"))
import master_log_rules  # noqa: E402
import verify  # noqa: E402


class Hub:
    """Mirrors the hub: a second close of one case is a 409."""
    def __init__(self):
        self.closed = set()

    def post(self, path, body):
        cid = path.split("/")[2]
        if path.endswith("/close"):
            if cid in self.closed:
                return 409, {"error": "conflict"}
            self.closed.add(cid)
        return 200, {}


class GoodEvent(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.sensors = os.path.join(self.tmp, "sensors")
        os.mkdir(self.sensors)
        for name, code in (("ok-sensor", 0), ("bad-sensor", 1)):
            p = os.path.join(self.sensors, name)
            with open(p, "w") as f:
                f.write("#!/bin/sh\nexit %d\n" % code)
            os.chmod(p, stat.S_IRWXU)
        self.logdir = os.path.join(self.tmp, "ml")
        self.env = {k: os.environ.get(k) for k in
                    ("MASTER_LOG_DIR", "MASTER_LOG_JOURNAL", "PAIN_INPUTS_DIR")}
        os.environ["MASTER_LOG_DIR"] = self.logdir
        os.environ["MASTER_LOG_JOURNAL"] = "0"
        os.environ.pop("PAIN_INPUTS_DIR", None)
        self.hub = Hub()

    def tearDown(self):
        for k, v in self.env.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
        shutil.rmtree(self.tmp)

    def lines(self):
        p = os.path.join(self.logdir, "master.jsonl")
        if not os.path.exists(p):
            return []
        with open(p) as f:
            return [json.loads(x) for x in f if x.strip()]

    def good(self):
        return [r for r in self.lines() if r["kind"] == "good.case.closed"]

    def run_check(self, cid, sensor):
        return verify.check(self.hub.post, {"id": cid}, {"sensor": sensor}, self.sensors)

    def test_cleared_writes_one_line(self):
        self.assertEqual(self.run_check("c1", "ok-sensor"), "closed")
        g = self.good()
        self.assertEqual(len(g), 1)
        self.assertEqual(g[0]["part"], "pain")
        self.assertEqual(g[0]["subject"], "c1")
        self.assertIn("ok-sensor", g[0]["msg"])
        self.assertEqual(g[0]["level"], 1)

    def test_not_cleared_writes_none(self):
        self.assertEqual(self.run_check("c2", "bad-sensor"), "diagnosing")
        self.assertEqual(self.good(), [])

    def test_second_close_writes_none(self):
        self.run_check("c3", "ok-sensor")
        self.assertEqual(self.run_check("c3", "ok-sensor"), "skip")
        self.assertEqual(len(self.good()), 1)

    def test_rule_file_loads(self):
        rules = master_log_rules.load_rules("pain")
        found = [r for r in rules if r["kind"] == "good.case.closed"]
        self.assertEqual(len(found), 1)
        self.assertEqual(found[0]["level"], 1)


if __name__ == "__main__":
    unittest.main()
