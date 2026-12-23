#!/usr/bin/env python3
"""Sensor state_mismatch (#2280). usage: python3 -I tests/pain/test_sensor_state_mismatch.py

One case per RCA (0006, 0007, 0014, 0022, 0024): a fixture with that pain
exits 1, names the RCA, and raises with its source; the fixed fixture exits 0.
Also: no input exits 1, and without PAIN_RAISE=1 nothing is raised.
"""
import json, os, subprocess, sys, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "state-mismatch")


def task(card, state, **payload):
    return {"id": "t%d" % card, "state": state, "payload": dict(payload, card=card)}


def card(n, column, labels=(), block=True):
    return {"card": n, "column": column, "labels": list(labels), "status_block": block}


def good():
    hub = {"tasks": [task(1, "claimed"), task(2, "ready"), task(3, "done", verify=True),
                     task(4, "ready", blocked=True)]}
    board = {"task_line": "#1 working",
             "cards": [card(1, "Now"), card(2, "Queued"), card(3, "Verify"),
                       card(4, "Queued", ["blocked"])]}
    return hub, board


class StateMismatch(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.d = td.name

    def run_s(self, hub, board, raise_=False):
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin")}
        if hub is not None:
            p = os.path.join(self.d, "hub.json")
            with open(p, "w") as f:
                json.dump(hub, f)
            env["PAIN_HUB_TASKS_FILE"] = p
        if board is not None:
            p = os.path.join(self.d, "board.json")
            with open(p, "w") as f:
                json.dump(board, f)
            env["PAIN_BOARD_FILE"] = p
        log = os.path.join(self.d, "raised")
        if raise_:
            stub = os.path.join(self.d, "stub")
            with open(stub, "w") as f:
                f.write('#!/bin/sh\necho "$@" >> %s\n' % log)
            os.chmod(stub, 0o755)
            env["PAIN_CMD"] = stub
            env["PAIN_RAISE"] = "1"
        r = subprocess.run([SENSOR, "c1"], env=env, capture_output=True, text=True, timeout=30)
        raised = ""
        if os.path.exists(log):
            with open(log) as f:
                raised = f.read()
        return r.returncode, r.stdout, raised

    def case(self, rca, mutate):
        hub, board = good()
        self.assertEqual(self.run_s(hub, board)[0], 0)
        mutate(hub, board)
        rc, out, raised = self.run_s(hub, board, True)
        self.assertEqual(rc, 1, out)
        self.assertIn(rca + ":", out)
        self.assertIn("--kind state_mismatch --source rca." + rca, raised)
        self.assertEqual(self.run_s(*good())[0], 0)  # the fix

    def test_0006_column_or_label_differs(self):
        self.case("0006", lambda h, b: b["cards"][2].update(column="Backlog"))
        self.case("0006", lambda h, b: b["cards"][3].update(labels=[]))

    def test_0007_task_line_and_now_differ(self):
        self.case("0007", lambda h, b: b.update(task_line="#99 elsewhere"))
        self.case("0007", lambda h, b: (h["tasks"].pop(0), b["cards"].pop(0)))

    def test_0014_now_column_drift(self):
        self.case("0014", lambda h, b: b["cards"][1].update(column="Now"))
        self.case("0014", lambda h, b: b["cards"][0].update(column="Queued"))

    def test_0022_task_line_card_not_in_now(self):
        self.case("0022", lambda h, b: b.update(task_line="#3 verify card"))

    def test_0024_status_block_missing(self):
        self.case("0024", lambda h, b: b["cards"][0].update(status_block=False))

    def test_bad_input_and_no_raise_without_cmd(self):
        hub, board = good()
        self.assertEqual(self.run_s(None, board)[0], 1)
        self.assertEqual(self.run_s(hub, None)[0], 1)
        self.assertEqual(self.run_s({"nope": 1}, board)[0], 1)
        board["cards"][0]["status_block"] = False
        rc, out, raised = self.run_s(hub, board)
        self.assertEqual((rc, raised), (1, ""))


if __name__ == "__main__":
    unittest.main()
