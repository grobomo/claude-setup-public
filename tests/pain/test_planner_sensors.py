#!/usr/bin/env python3
"""Planner pain sensors and producers (card 3350 of #1728).
usage: python3 -I tests/pain/test_planner_sensors.py"""
import json, os, subprocess, sys, tempfile, time, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
S = os.path.join(ROOT, "modules", "pain", "sensors")
P = os.path.join(ROOT, "modules", "pain", "producers")
sys.path.insert(0, os.path.join(ROOT, "modules", "pain"))
import verify  # noqa: E402

MIN = 60


def rd(p):
    with open(p) as f:
        return f.read()


def run(path, env, *args):
    e = {"PATH": os.environ.get("PATH", "/usr/bin:/bin")}
    e.update(env)
    return subprocess.run([path, *args], env=e, capture_output=True, text=True, timeout=30)


class T(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.d = td.name

    def w(self, name, text):
        p = os.path.join(self.d, name)
        with open(p, "w") as f:
            f.write(text)
        return p

    def starved(self, standby_min, post_min_ago, **env):
        now = time.time()
        f = self.w("in.json", json.dumps({
            "standby": [{"worker": "w1", "since": now - standby_min * MIN}],
            "last_post": None if post_min_ago is None else now - post_min_ago * MIN}))
        return run(os.path.join(S, "planner-starved"), dict(PAIN_PLANNER_FILE=f, **env), "c").returncode

    def test_standby_31_no_post_raises(self):
        self.assertEqual(self.starved(31, None), 1)

    def test_standby_31_old_post_raises(self):
        self.assertEqual(self.starved(31, 45), 1)

    def test_standby_31_post_20_ago_ok(self):
        self.assertEqual(self.starved(31, 20), 0)

    def test_standby_29_ok(self):
        self.assertEqual(self.starved(29, None), 0)

    def test_no_standby_ok(self):
        f = self.w("in.json", '{"standby": [], "last_post": null}')
        self.assertEqual(run(os.path.join(S, "planner-starved"), {"PAIN_PLANNER_FILE": f}).returncode, 0)

    def test_bad_or_missing_input_is_1(self):
        s = os.path.join(S, "planner-starved")
        self.assertEqual(run(s, {}).returncode, 1)
        self.assertEqual(run(s, {"PAIN_PLANNER_FILE": os.path.join(self.d, "none")}).returncode, 1)
        self.assertEqual(run(s, {"PAIN_PLANNER_FILE": self.w("b", "{")}).returncode, 1)
        self.assertEqual(run(s, {"PAIN_PLANNER_FILE": self.w("c", '{"standby": [{"worker": "w", "since": "x"}], "last_post": null}')}).returncode, 1)

    def fake_pain(self):
        log = os.path.join(self.d, "pain.log")
        cmd = self.w("pain", '#!/bin/sh\necho "$*" >> %s\n' % log)
        os.chmod(cmd, 0o755)
        return cmd, log

    def test_starved_raises_only_with_flag(self):
        cmd, log = self.fake_pain()
        self.starved(40, None, PAIN_CMD=cmd)
        self.assertFalse(os.path.exists(log))
        self.starved(40, None, PAIN_CMD=cmd, PAIN_RAISE="1")
        self.assertIn("--kind planner_starved", rd(log))

    def test_raised_one_case_per_key(self):
        cmd, log = self.fake_pain()
        now = time.time()
        rows = [{"t": now - 60, "key": "k1", "text": "a"}, {"t": now - 30, "key": "k1", "text": "b"},
                {"t": now - 20, "key": "k2", "text": "c"}]
        f = self.w("p.jsonl", "".join(json.dumps(r) + "\n" for r in rows) + "junk\n")
        r = run(os.path.join(S, "planner-raised"), {"PAIN_PLANNER_PAINS_FILE": f, "PAIN_CMD": cmd, "PAIN_RAISE": "1"})
        self.assertEqual(r.returncode, 1)
        calls = rd(log).splitlines()
        self.assertEqual(len(calls), 2)
        self.assertEqual(sum("--key planner-k1" in c for c in calls), 1)

    def test_raised_two_rows_one_key_one_case(self):
        cmd, log = self.fake_pain()
        now = time.time()
        f = self.w("p.jsonl", "".join(json.dumps({"t": now - i, "key": "same"}) + "\n" for i in (5, 9)))
        run(os.path.join(S, "planner-raised"), {"PAIN_PLANNER_PAINS_FILE": f, "PAIN_CMD": cmd, "PAIN_RAISE": "1"})
        self.assertEqual(len(rd(log).splitlines()), 1)

    def test_raised_old_or_empty_clean_missing_unknown(self):
        s = os.path.join(S, "planner-raised")
        old = self.w("o", json.dumps({"t": time.time() - 7200, "key": "k"}) + "\n")
        self.assertEqual(run(s, {"PAIN_PLANNER_PAINS_FILE": old}).returncode, 0)
        self.assertEqual(run(s, {"PAIN_PLANNER_PAINS_FILE": self.w("e", "")}).returncode, 0)
        self.assertEqual(run(s, {"PAIN_PLANNER_PAINS_FILE": os.path.join(self.d, "none")}).returncode, 1)

    def state(self, hb=None, seen=None, ticks=None):
        for n, v in (("router-heartbeat.json", hb), ("p0-standby-seen.json", seen)):
            if v is not None:
                self.w(n, v)
        # planner-ticks.jsonl lives in the writer's own dir (start-planner-run)
        pd = os.path.join(self.d, "planner-run")
        os.makedirs(pd, exist_ok=True)
        if ticks is not None:
            with open(os.path.join(pd, "planner-ticks.jsonl"), "w") as f:
                f.write(ticks)
        return {"PAIN_STATE_DIR": self.d, "PLANNER_STATE_DIR": pd}

    def test_producer_snapshot(self):
        now = time.time()
        hb = json.dumps({"workers": {"w1": {"state": "p0-standby", "sub": "none-startable"},
                                     "w2": {"state": "p0-standby", "sub": "in-review"},
                                     "w3": {"state": "busy"}}})
        seen = json.dumps({"w1": int(now - 31 * MIN), "w2": int(now - 31 * MIN)})
        ticks = json.dumps({"t": now - 50 * MIN, "result": "posted"}) + "\n" + json.dumps({"t": now - 5, "result": "skipped"}) + "\n"
        r = run(os.path.join(P, "planner-starved"), self.state(hb, seen, ticks))
        self.assertEqual(r.returncode, 0, r.stderr)
        d = json.loads(r.stdout)
        self.assertEqual([x["worker"] for x in d["standby"]], ["w1"])
        self.assertAlmostEqual(d["last_post"], now - 50 * MIN, delta=2)
        # the producer output feeds the sensor: standby 31 min, post 50 min ago
        f = self.w("snap", r.stdout)
        self.assertEqual(run(os.path.join(S, "planner-starved"), {"PAIN_PLANNER_FILE": f}).returncode, 1)

    def test_producer_missing_ticks_is_unknown(self):
        env = self.state(json.dumps({"workers": {}}), "{}")
        self.assertEqual(run(os.path.join(P, "planner-starved"), env).returncode, 3)
        self.assertEqual(run(os.path.join(P, "planner-raised"), env).returncode, 3)

    def test_producer_raised_copies_valid_rows(self):
        env = self.state(None, None, None)
        self.w("planner-pains.jsonl", '{"t": 1, "key": "a", "text": "x"}\nnot json\n{"t": 2}\n')
        r = run(os.path.join(P, "planner-raised"), env)
        self.assertEqual(r.returncode, 0)
        self.assertEqual([json.loads(x)["key"] for x in r.stdout.splitlines()], ["a"])

    def test_producer_reads_real_start_planner_run_row(self):
        # a row written by the real log_row, in the writer's default dir
        import importlib.machinery, importlib.util
        ld = importlib.machinery.SourceFileLoader("spr", os.path.join(ROOT, "modules", "runner", "start-planner-run"))
        m = importlib.util.module_from_spec(importlib.util.spec_from_loader("spr", ld))
        ld.exec_module(m)
        home = os.path.join(self.d, "home")
        pd = os.path.join(home, ".local", "state", "planner-run")
        m.log_row(pd, "posted", keys=["dl-1"], now=int(time.time()) - 50 * MIN)
        self.w("router-heartbeat.json", json.dumps({"workers": {"w1": {"state": "p0-standby", "sub": "none-startable"}}}))
        self.w("p0-standby-seen.json", json.dumps({"w1": int(time.time() - 31 * MIN)}))
        r = run(os.path.join(P, "planner-starved"), {"PAIN_STATE_DIR": self.d, "HOME": home, "PLANNER_STATE_DIR": ""})
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertAlmostEqual(json.loads(r.stdout)["last_post"], time.time() - 50 * MIN, delta=3)

    def _ticks12(self, rows):
        now = time.time()
        rows = [{"t": now - (20 - i), "result": r, "why": w} for i, (r, w) in enumerate(rows)]
        return "\n".join(json.dumps(x) for x in rows) + "\n"

    def _yield_msg(self, rows):
        env = self.state(json.dumps({"workers": {}}), "{}", self._ticks12(rows))
        r = run(os.path.join(P, "planner-starved"), env)
        self.assertEqual(r.returncode, 0, r.stderr)
        d = json.loads(r.stdout)
        s = run(os.path.join(S, "planner-starved"), {"PAIN_PLANNER_FILE": self.w("snap", r.stdout)})
        return d, s.stdout

    def test_top_refusal_in_yield_message(self):
        rows = [("refused", "no evidence entry for x")] * 3 + [("refused", "claim limit hit")] \
            + [("skipped", "")] * 8
        d, out = self._yield_msg(rows)
        self.assertEqual(d["top_refusal"], {"reason": "no evidence entry", "count": 3})
        self.assertIn("planner yield low", out)
        self.assertIn("top refusal: no evidence entry (3)", out)

    def test_no_refusals_no_suffix(self):
        d, out = self._yield_msg([("skipped", "")] * 12)
        self.assertNotIn("top_refusal", d)
        self.assertIn("planner yield low", out)
        self.assertNotIn("top refusal", out)

    def test_wiring(self):
        for name, var in (("planner-starved", "PAIN_PLANNER_FILE"), ("planner-raised", "PAIN_PLANNER_PAINS_FILE")):
            self.assertEqual(verify.INPUT_FILES[name][0][0], var)
            self.assertEqual(verify.INPUT_FILES[name][0][1], name)
            self.assertTrue(os.access(os.path.join(S, name), os.X_OK))
            self.assertTrue(os.access(os.path.join(P, name), os.X_OK))
            self.assertIn("\n%s 300" % name, rd(os.path.join(ROOT, "tools", "fill-pain-inputs")))
        cat = json.loads(rd(os.path.join(ROOT, "modules", "pain", "catalog.json")))["kinds"]
        self.assertEqual(cat["planner_starved"]["sensor"], "planner-starved")
        self.assertEqual(cat["planner_raised"]["sensor"], "planner-raised")

    def test_missing_input_dir_file_is_not_cleared(self):
        # verify.cleared with an inputs dir lacking the file: never healthy
        self.assertFalse(verify.cleared("planner-starved", "c", S, self.d))


if __name__ == "__main__":
    unittest.main(verbosity=1)
