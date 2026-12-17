# Lesson: measure "how long has it waited" from createdAt, never updatedAt (#1067)

PR 674 sat open 9.6 h while workers kept pushing fixes, so updatedAt stayed fresh; only the next-day scorecard (createdAt) saw it. The alarm now uses createdAt too (OLD PR, limit 4 h, same as SCORE_PR_HOURS; keep the two equal). Any text with a growing number (hours) must be stripped from the watchdog key (check-office), or each hour is a new alarm. Cache slow calls (gh) when a Stop hook runs the tool.

Source: #1067, #1063, #1064.
