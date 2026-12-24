# Lesson: a "via-secretary" poster line is a promise, so give each one a test that runs the gate (#2758)
Topics: board-and-github workers
<!-- Index: Lesson: test each poster against the claim gate (#2758) -->

The planner post (start-planner-run) had no Evidence part, so a title with "1728 card" would be refused. Same gap as #2089. Fix: keep the starved line and plan lines in one kept-output file and cite it; tests/test_planner_post_evidence.sh runs claim_gate.check on the real post (CLAIM_GATE_HOOK=/nonexistent, no model call).

Gotcha: tests that run a poster write kept files, so set STATE_DIR to a temp dir.
