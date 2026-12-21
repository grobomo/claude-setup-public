"""#1756: PR title rules on merge, the three cases of the card."""
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "tools"))
import pr_title  # noqa: E402

C = pr_title.card_and_part


class T(unittest.TestCase):
    def test_1751_same_card_is_partial(self):
        self.assertEqual(C("#1751 Deny hook: allow approve-pr N REASON (part of #1751)"),
                         ("1751", "1751"))

    def test_1755_other_epic_is_full(self):
        self.assertEqual(C("#1755 Harness skeleton: fake clock, gh, claude (part of #1728)"),
                         ("1755", None))

    def test_1754_pr_n_of_m(self):
        self.assertEqual(C("#1754 Hub API contract and schema test (PR 1 of 2)"),
                         ("1754", "1754"))
        self.assertEqual(C("#1754 Hub stub (PR 2 of 2)"), ("1754", None))
        self.assertEqual(C("#1754 Hub (pr 3 of 2)"), ("1754", None))

    def test_no_lead_part_card(self):  # #834
        self.assertEqual(C("Review follow-up (part of #9)"), ("9", "9"))
        self.assertEqual(C("plain title"), (None, None))

    def test_default_card_from_branch(self):
        self.assertEqual(C("Fix thing (PR 1 of 3)", "42"), ("42", "42"))
        self.assertEqual(C("Fix thing", "42"), ("42", None))

    def test_plain_full(self):
        self.assertEqual(C("#5 Done"), ("5", None))


if __name__ == "__main__":
    unittest.main()
