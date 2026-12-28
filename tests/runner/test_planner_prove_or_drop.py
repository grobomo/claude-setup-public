"""#3641, decision 0252: the planner proves a claim or drops it, never
hedges it as 'I think'. Run: python3 -I tests/runner/test_planner_prove_or_drop.py
1. revise() prompt has no 'I think' and says to drop the named sentences.
2. a revised post holding an 'I think' sentence is cleaned before it posts.
3. planner-brief.md: no 'I think' instruction; Claim gate part says
   whole line with path:line, else dropped, unknown as Not checked: X; test: Y."""
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest

D = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
RUN = os.path.join(D, "modules", "runner", "start-planner-run")
BRIEF = os.path.join(D, "modules", "runner", "planner-brief.md")


# a whole line of the draft: #3744 only_drops keeps no other line
KEEP = ("Plan: no p0-of-1728 card is startable (evidence 1). Draft"
        " cards, stop-the-bleeding first:\n")


class T(unittest.TestCase):
    def run_tick(self, reviser_out, accept="alpha test passes"):
        """Fake post refuses once (reason names no card), then takes
        the text; fake reviser records stdin and prints REVISER_OUT."""
        t = tempfile.mkdtemp()
        self.addCleanup(subprocess.run, ["rm", "-rf", t])

        def w(name, text, mode=None):
            p = os.path.join(t, name)
            with open(p, "w") as f:
                f.write(text)
            if mode:
                os.chmod(p, mode)
            return p
        cards = w("cards.json", json.dumps([{
            "number": 1728, "state": "OPEN", "status": "Now",
            "labels": ["P0"], "title": "P0"}]))
        items = w("items.json", json.dumps([{
            "step": "C1", "title": "first fix", "files": ["tools/a"],
            "accept": accept}]))
        w("log", "")
        w("out.txt", reviser_out)
        post = w("say", "#!/bin/sh\n"
                 f"if [ ! -f {t}/n ]; then touch {t}/n\n"
                 "printf 'refused by the evidence gate (#1607):\\n"
                 "  - unsourced claim in the post\\n' >&2\nexit 2\nfi\n"
                 f'cp "$5" {t}/posted.md\n', 0o755)
        rev = w("rev", f"#!/bin/sh\ncat > {t}/prompt.txt\ncat {t}/out.txt\n",
                0o755)
        env = dict(os.environ, CLAIM_GATE_HOOK="/nonexistent",
                   PLANNER_CHAIN="0", PLANNER_CARDS_CMD=f"cat {cards}",
                   PLANNER_DRAFT_CMD=f"cat {items}",
                   PLANNER_MAIN_LOG_CMD=f"cat {t}/log",
                   PLANNER_POST_CMD=post, PLANNER_REVISE_CMD=rev,
                   PLANNER_SCAN_CMD="true", PLANNER_ROUTER_STATE=f"{t}/none")
        p = subprocess.run([sys.executable, "-I", RUN, "--state-dir",
                            f"{t}/ps"], env=env, capture_output=True,
                           text=True, timeout=60)
        def rd(n):
            q = os.path.join(t, n)
            if not os.path.exists(q):
                return ""
            with open(q) as f:
                return f.read()
        return p, rd("prompt.txt"), rd("posted.md")

    def test_revise_prompt_says_drop_not_i_think(self):
        p, prompt, _ = self.run_tick(KEEP)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("unsourced claim in the post", prompt)  # the reason
        self.assertNotRegex(prompt, r"(?i)\bI think\b")
        self.assertIn("Drop the sentences the reasons name", prompt)

    def test_i_think_sentence_dropped_before_post(self):
        # #3754: the hedge is in the draft itself, so only_drops keeps
        # the line and only drop_hedges can remove the sentence
        acc = "alpha test passes. I think the router is idle."
        p, prompt, _ = self.run_tick(KEEP, accept=acc)
        line = [x for x in prompt.split("\n") if "router is idle" in x]
        self.assertTrue(line, prompt)
        p, _, posted = self.run_tick(KEEP + line[0] + "\n", accept=acc)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn(line[0].split(" I think")[0].strip(), posted)
        self.assertNotRegex(posted, r"(?i)\bI think\b")
        self.assertNotIn("router is idle", posted)
        self.assertNotIn("this is slow", posted)
        self.assertIn("Plan: no p0-of-1728 card is startable", posted)

    def test_brief_claim_gate_part(self):
        text = open(BRIEF).read()
        self.assertNotRegex(text, r"(?i)\bI think\b")
        part = text.split("Claim gate", 1)[1].split("Pinned workers")[0]
        flat = re.sub(r"\s+", " ", part)
        self.assertIn("quotes a whole line with its path:line", flat)
        self.assertIn("Any other claim is dropped", flat)
        self.assertIn('"Not checked: X; test: Y"', flat)


if __name__ == "__main__":
    unittest.main()
