#!/usr/bin/env python3
"""#4155 (RCA 0057 option G): the reply quote carries its author, and
the prompt tells the receptionist what a quoted question means."""
import os, re, sys, unittest
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, D)
import chat_threads, ask_rules

SERVE = open(os.path.join(D, "serve-comms-app.py"), encoding="utf-8").read()


class T(unittest.TestCase):
    def test_tag_update(self):
        self.assertEqual(chat_threads.quote_tag("update", "14:43 CST"),
                         "[update, claude, 14:43 CST] ")

    def test_tag_receptionist(self):
        self.assertEqual(chat_threads.quote_tag("claude"), "[receptionist] ")

    def test_js_builds_same_tag(self):
        # no node here: read the JS name ternary and the format out of
        # quote() and rebuild the tag in Python; it must equal quote_tag
        i = SERVE.index("function quote(t,who,at)")
        js = SERVE[i:i + 600]
        m = re.search(r'"> \["\+\(who=="claude"\?"([^"]+)":who=="update"'
                      r'\?"([^"]+)":who\)\+\(at\?", "\+at:""\)\+"\] "', js)
        self.assertTrue(m, "JS tag expression changed: update this test")
        names = {"claude": m.group(1), "update": m.group(2)}
        for who in ("claude", "update", "user", "worker"):
            for at in ("", "14:43 CST"):
                tag = "[%s%s] " % (names.get(who, who), ", " + at if at else "")
                self.assertEqual(tag, chat_threads.quote_tag(who, at))

    def test_rule_in_prompt(self):
        # a plain literal: tools parse RECEPTION_PROMPT with ast.literal_eval
        i = SERVE.index("RECEPTION_PROMPT = (")
        p = re.sub(r'"\s*"', "", SERVE[i:i + 9000])  # join literals
        self.assertIn(ask_rules.QUOTE_RULE, p)
        self.assertNotIn("ask_rules.QUOTE_RULE", p)


if __name__ == "__main__":
    unittest.main()
