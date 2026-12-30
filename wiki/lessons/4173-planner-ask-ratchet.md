# Lesson: a per-item cost that ignores fixed overhead makes a cap feed on itself (#4173)
Topics: workers testing

draft_s / items charges the fixed part to each item. At 1 item it looks huge, so the cap stays at 1 and only 1-item rows come in. Fit fixed + per_item * n instead, and test with rows that have a fixed part. Check: tests/runner/test_planner_cap_ask_fit.py. See wiki/rca/0068-planner-ask-ratchet.md.
