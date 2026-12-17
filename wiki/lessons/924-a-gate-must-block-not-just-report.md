# Lesson: a health check that only alerts is not a gate; make its failure stop the work it guards (#924)

The router ran an automatic exam per worker (#756) and queued one alert when it failed, but a failed exam only kept "hinted" cards away. claude6's exam failed in 1 s with "Not logged in", and the router still gave it card #920; that run also ended in 1 s, "Not logged in", and counted as a failure against the card. The heartbeat said "no-cards", so nothing looked broken.

Two fixes, one idea: a known-bad worker must not get work, and its state must name the reason.
- A failed last exam row now blocks every card (state "exam-failed"), and the alert says why ("Not logged in" from the exam log).
- A run whose last message starts with "Not logged in" marks the worker (LOGIN-MISSING/NAME, state "login-missing") and puts the card back with no failure: the run failed because of the worker, not the card. The same "not counted" path as the usage limit (#676) is reused.

Match such messages at the START of the last message only: a worker that fixes this very bug may write "Not logged in" in its summary.

Check: `bash tests/test_route_cards_to_workers.sh` -> EX11-EX13 and LG1-LG6 pass.
