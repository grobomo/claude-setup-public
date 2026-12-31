# RCA: split drops Plan items, feed then drops their keys (#4687)
<!-- Index: RCA: split drops Plan items and the feed drops their keys (#4687) -->

Symptom: since 14:31 CST, 44 delegates filed since 20:31Z, 38 with no card title; 4 keys feed-dropped "posted 2x, no card".

Why 1: the split run's JSON left items out (or had no usable JSON at all).
Why 2: nothing said so. split_left_out (#3569) needs "N. Card KEY: TITLE"; the planner writes "N. KEY: TITLE", so it never matched.
Why 3: split_map_note had its own regex with "Card" optional; two readers, two formats.
Why 4: the tests used the "Card" form, not the planner's real output.
Why 5: the feed counted every "posted" tick toward the 2x drop, even when the split that followed made no card, so a broken split dropped keys for good.

Fix (#4687): one parser (plan_lines) for both readers; "not filed" rows and log lines; feed ignores posts followed within 30 min by a failed split, and posts before a one-time cut (22:50Z 2026-12-31) so dropped keys are offered again. Tests use the real format.
Proof signal: 3 days after deploy, 0 posted keys with no card and no "not filed" row.
