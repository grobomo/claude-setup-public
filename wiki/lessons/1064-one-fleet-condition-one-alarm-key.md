# Lesson: a fleet-wide condition needs one alarm key, not one per worker (#1064)

NO CARDS (every worker-ok card in Queued held by a review route) is a fact about the fleet, but the alarm was keyed `{worker}:nocards`, so 3 idle workers made 3 streaks and 19 of 36 daily alarm streaks (scorecard limit 30). Key a condition by what causes it: `router:nocards`, with the affected workers in the message. Two knock-on points: the watchdog key is the alarm text, so a changing worker list must be stripped from the key (check-office does), and `worker-alarm ack` now takes the free workers (all of them) or `nocards`.

Source: #1064, #325.
