#!/usr/bin/env python3
"""#4155 (RCA 0057 option G): the reply quote carries its author, and
the prompt tells the receptionist what a quoted question means."""
import os, re, sys, unittest
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, D)
import chat_threads

SERVE = open(os.path.join(D, "serve-comms-app.py"), encoding="utf-8").read()


class T(unittest.TestCase):
    def test_tag_update(self):
        self.assertEqual(chat_threads.quote_tag("update", "14:43 CST"),
                         "[update, claude, 14:43 CST] ")

    def test_tag_receptionist(self):
        self.assertEqual(chat_threads.quote_tag("claude"), "[receptionist] ")

    def test_js_builds_same_tag(self):
        # the reply button passes who and time, and the JS writes the tag
        self.assertIn("quote(t,who,at)", SERVE)
        self.assertIn('"update, claude"', SERVE)
        self.assertIn('"> ["+', SERVE)

    def test_rule_in_prompt(self):
        # a plain literal: tools parse RECEPTION_PROMPT with ast.literal_eval
        i = SERVE.index("RECEPTION_PROMPT = (")
        p = re.sub(r'"\s*"', "", SERVE[i:i + 8000])  # join literals
        self.assertIn("starts with a line '> [AUTHOR, TIME] text'", p)
        self.assertIn("Do not apologize", p)
        self.assertNotIn("_ask_rules", SERVE)


if __name__ == "__main__":
    unittest.main()
