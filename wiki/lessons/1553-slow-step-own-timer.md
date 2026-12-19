# Lesson: a step that always spends its full time budget belongs in its own timer, not in a loop that other work waits on (#1553)
Topics: deploy-and-services workers

The wake run did routing (fast, latency matters) and the merge sweep (spends its 280 s budget by design) in series, so every free worker waited a full sweep for its next card (#1420). Speeding up merges would not help: the sweep fills whatever budget it gets. Split by latency need: a separate systemd timer for the budget-bound job, and keep a flag so hosts without the timer still run it inline. Test the gate against a fake unit-file path, never the host's real one, or the test result depends on what is installed.
