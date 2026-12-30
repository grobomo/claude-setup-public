# Lesson: test a "done when" number with the card's real evidence rows, not flatter ones (#4189)
Topics: testing workers

#3756 claimed cap_ask >= 8 but tested rows of 920-1050 s; the real rows (3-9 items, 920-1280 s) fit about 700 s + 60 s per item, and the 1050 s budget (0.7 * 1500) gives 5. When a target depends on data, put that data in the test and state the gap if the target is missed. Check: tests/runner/test_planner_cap_ask_fit.py test_evidence_rows_cap_is_budget_bound.
