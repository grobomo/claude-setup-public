# Lesson: a guard keyed on labels misses state kept elsewhere; check the pin files too (#4163)
Topics: workers

A card can carry the manager label and still be pinned to a worker. The #818 guard read labels only, so a manager task line named a pinned worker card. Every writer of a task line must read STATE_DIR/PIN, and a test needs one case where the label says "allowed" and the pin says "no" (RCA 0066).
