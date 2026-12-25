#!/usr/bin/env python3
"""run_due prints the tick duration and posts a clock-slow-tick pain
over CLOCK_SLOW_TICK_SEC (#3108, part of #1728). Fake clock, no sleeping."""
import contextlib, io, os, sys, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "clock"))
import jobs  # noqa: E402


class Hub:
    def __init__(self):
        self.pains = []

    def call(self, method, path, body=None, key=None):
        if path == "/pain":
            self.pains.append(body)
        return {}


def fake(secs):
    it = iter([100.0, 100.0 + secs])
    return lambda: next(it)


class T(unittest.TestCase):
    def run_tick(self, secs, limit=None):
        env = dict(os.environ)
        os.environ.pop("CLOCK_SLOW_TICK_SEC", None)
        if limit:
            os.environ["CLOCK_SLOW_TICK_SEC"] = limit
        self.addCleanup(lambda: (os.environ.clear(), os.environ.update(env)))
        hub, out = Hub(), io.StringIO()
        with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(out):
            jd = os.path.join(d, "jobs.d")
            os.mkdir(jd)
            jobs.run_due(hub, jd, os.path.join(d, "state"), clock=fake(secs))
        return hub, out.getvalue()

    def test_slow_posts_one(self):
        hub, out = self.run_tick(130)
        self.assertRegex(out, r"tick \d+ took 130\.0 s")
        self.assertEqual([p["fingerprint"] for p in hub.pains], ["clock-slow-tick"])

    def test_fast_posts_none(self):
        hub, out = self.run_tick(30)
        self.assertRegex(out, r"tick \d+ took 30\.0 s")
        self.assertEqual(hub.pains, [])

    def test_env_raises_limit(self):
        hub, out = self.run_tick(130, "200")
        self.assertIn("took 130.0 s", out)
        self.assertEqual(hub.pains, [])


if __name__ == "__main__":
    unittest.main()
