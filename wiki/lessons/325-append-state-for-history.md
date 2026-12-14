# Lesson: a "now" status file cannot answer "how long, over the last day": append it each tick (#325)

The manager scorecard needed "minutes a worker sat idle in the last 24 h". The router already wrote why each worker was idle, but into `router-heartbeat.json`, which it replaces on every run: it only ever knows the present. Nothing kept the past, so the number could not be computed from what existed.

Fix: the job that already runs every 2 minutes (the wake script) appends the heartbeat as one JSON line to a history file and trims it to about 2 days. The reader sums the time from each line to the next and caps each gap (5 min), so hours with the router off are not counted as idle. Duplicate lines (the router failed and left the old heartbeat) are merged by their timestamp.

Check: `wc -l router-history.jsonl` grows by one per wake tick while the router is on; `score-manager.py OWNER/REPO` prints an idle line instead of "no data".
