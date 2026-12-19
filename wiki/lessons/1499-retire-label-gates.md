# Lesson: when a label is retired, a code path that tested "has label" must flip to "not held", and its alarms die with it (#1499)
Topics: workers board-and-github

Retiring worker-ok meant mapping each old test to the new rule (worker_card.held_back). "No worker-ok" used to mean a manager card; now it means a worker card, so check-queued-cards could no longer alert on it and its tests had to be rewritten around held cards. Grep for readers first, then decide per reader whether the check inverts, disappears or stays as legacy.
