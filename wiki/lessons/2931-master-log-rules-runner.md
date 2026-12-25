# Lesson: check a card's "done when" numbers against the shipped rules before testing them (#2931)
Topics: pain testing

The card said 100 identical `job.failed` lines give one pain-raise call. With the shipped `master-log-rules/jobs.json` that is false: `job.failed` has a threshold (2 in an hour -> level 3), and the rules library acts again once when a repeat reaches a higher level, so the flood gives two calls (level 2, then level 3). The runner test proves the card's claim with a fixture rules dir (no threshold) and a second test pins the shipped behaviour (two calls, one repeat line), so neither can drift silently.

Also: a kill switch that only stops raising must still move the cursor, or turning it back on replays every line logged while it was off.

Check: `python3 -I modules/pain/tests/test_apply_master_log_rules.py` (tests `test_100_identical...` and `test_shipped_rules_threshold...`).
