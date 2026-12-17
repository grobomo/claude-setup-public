# Lesson: grep for the existing mechanism before designing a card; most of "routing to a worker" already lived in secretary (#1135)

Card E asked for comments on a worker's card to reach that worker. The #295 routes.db map and `secretary answers` already did that; only the exceptions (decision words, new issues) and a log line were missing. Reading `routed_worker` first cut the change to one small function, `worker_for`, used by all three callers (first_ready, answers, held), so the rules cannot drift apart.

Check: `grep -n routed_worker tools/secretary` and list every caller before adding a rule.
