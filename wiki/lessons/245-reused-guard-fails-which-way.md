# Lesson: a reused safety check may fail the wrong way for the new caller (#245)

The health runner's auto-repair must not restart a service while `tools/ship` swaps the live tree. `ship_running()` in keep-working-on-stop.py already answers that, but when /proc cannot be read it returns False ("no ship"). For its first caller that is fine; for a restarter, False means "go ahead", so an unreadable /proc would let a restart run mid-swap. The repair wraps it: /proc unreadable or the import broken counts as "ship running", so the repair waits. Before reusing a guard, read its error path and ask "what does my code do with that answer?", then add a test where the guard's input is missing.

Check: modules/monitoring/health-checks/tests/test_run_health_checks.sh 19b (fake /proc removed -> no restart); the mutant that drops the strict pre-check fails 19b.
