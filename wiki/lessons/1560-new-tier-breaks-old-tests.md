# Lesson: when a rule moves paths between tiers, grep the tests that name those paths (#1560)
<!-- Index: Lesson: a rule that moves paths between tiers || grep the tests that name those paths (#1560) -->
Topics: testing workers

#1552 moved office-watchdog from CODEOWNERS to tier P; an alarm-agent test that used that path as "protected" kept failing on main unnoticed. Check: run the module's own test file on a clean main before changing it, so you know which failures are yours.
