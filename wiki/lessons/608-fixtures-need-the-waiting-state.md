# Lesson: test fixtures must include the normal waiting state (#608)

Audit rule 1 failed every Queued card with no Agent. Its tests only had a clean card (worker-ok, agent set) and a bad card (no agent), so they passed. In real use the router sets Agent only when it routes a card, so every waiting worker-ok card has none: 18 false FAILs on the first manual run.

Rule: besides the good and bad extremes, add a fixture for the state most items are in most of the time (here: waiting, not yet picked up).

Check: `bash tests/test_audit_manager_role.sh` has a worker-ok card with no agent that must give no FAIL.
