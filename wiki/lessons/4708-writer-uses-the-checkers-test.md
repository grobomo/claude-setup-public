# Lesson: a writer that a checker judges must apply the checker's own test before it writes (#4708)
Topics: board-and-github testing
<!-- Index: Lesson 4708: secretary hand-off names an open manager card || same test as the watchdog -->

The secretary wrote '#N reading your comment' for worker cards; the office watchdog flagged it as rule:worker-card. The writer guarded with the board snapshot, the checker with GitHub labels, so they disagreed. The fix gives the writer the same test (open + manager label) and a cross test that feeds the writer's output to the checker's function.

Also: never back up to a fixed /tmp name during a mutation test. /tmp/sec.bak already existed (another user's old copy), cp over it failed, and the "restore" copied the stale file back. Use `mktemp -d`.

Check: `bash tests/test_secretary_handoff_card.sh` (case 1b runs rule_breaks on the hand-off line).
