"""#4588 (RCA 0135): a tick whose gate refuses one of two items writes the
dropped key and the gate's reason in the tick row's refused field.
Run: python3 -I tests/runner/test_planner_refused_reason.py
Fake draft and fake post command; no model, no board."""
import json
import os
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
START = os.path.join(REPO, "modules", "runner", "start-planner-run")
CARDS = [{"number": 1728, "state": "OPEN", "status": "Now",
          "labels": ["P0"], "title": "P0"}]
ITEMS = [
    {"step": "B1", "title": "fix a", "files": ["tools/a"], "problem": "p",
     "found": "f", "approach": "a", "accept": "a passes."},
    {"step": "B2", "title": "fix b", "files": ["tools/b"],
     "problem": "shared flawed claim here.", "found": "f", "approach": "a",
     "accept": "b passes."},
]
SAY = """#!/bin/sh
if grep -q 'shared flawed claim' "$5"; then
  printf 'refused by the evidence gate (#1607):\\n  - no evidence entry for "shared flawed claim here." %s\\n  - second\\n  - third\\n  - fourth\\n' "$LONG" >&2
  exit 2
fi
exit 0
"""


class T(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)

    def w(self, name, text, mode=0o644):
        p = os.path.join(self.t, name)
        with open(p, "w") as f:
            f.write(text)
        os.chmod(p, mode)
        return p

    def tick(self):
        cards = self.w("cards.json", json.dumps(CARDS))
        items = self.w("items.json", json.dumps(getattr(self, "items", ITEMS)))
        log = self.w("log", "")
        say = self.w("say", SAY, 0o755)
        env = dict(os.environ, PLANNER_CHAIN="0", CLAIM_GATE_HOOK="/nonexistent",
                   PLANNER_CARDS_CMD="cat " + cards,
                   PLANNER_DRAFT_CMD="cat " + items,
                   PLANNER_MAIN_LOG_CMD="cat " + log, PLANNER_POST_CMD=say,
                   PLANNER_SCAN_CMD="true", LONG="x" * 400,
                   PLANNER_ROUTER_STATE=os.path.join(self.t, "none"))
        sd = os.path.join(self.t, "ps")
        subprocess.run(["python3", "-I", START, "--state-dir", sd], env=env,
                       capture_output=True, timeout=120)
        with open(os.path.join(sd, "planner-ticks.jsonl")) as f:
            return [json.loads(l) for l in f][-1]

    def test_refused_field_has_key_and_reason(self):
        row = self.tick()
        self.assertEqual(row["result"], "posted")
        self.assertEqual(row["keys"], ["B1"])
        ref = row["refused"]
        self.assertEqual(list(ref), ["B2"])
        self.assertEqual(len(ref["B2"]), 3)  # at most 3 lines
        self.assertIn("shared flawed claim here.", ref["B2"][0])
        self.assertTrue(all(len(x) <= 300 for x in ref["B2"]))

    def test_no_drop_no_field(self):
        self.items = ITEMS[:1]
        row = self.tick()
        self.assertEqual(row["keys"], ["B1"])
        self.assertNotIn("refused", row)


if __name__ == "__main__":
    unittest.main()
