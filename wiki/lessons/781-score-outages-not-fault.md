# Lesson: a scorecard must subtract outages nobody controls (#781)

Two cards (#781 item wait 178 min, #782 alarm streak 154 min) came from one cause: the manager hit its weekly usage limit and sat idle until the reset. Waits that include such time blame the manager for the quota, and the "fix the cause" cards have nothing to fix. The scorer now reads usage-limits.csv, cuts limited time out of the waits and prints it as an info line. When a metric can be inflated by a known external window, subtract the window and still show it.

Check: modules/claude/daily-reflection/tests/test_score_manager.sh (limits, item, watchdog cases).
