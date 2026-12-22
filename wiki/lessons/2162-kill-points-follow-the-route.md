# Lesson: when a step switches to another hub route, move the harness kill point that names the old route too (#2162)
Topics: testing general

Promote's verify moved from GET /health to GET /events (lesson 1762: an existing read route already gives the newest event id, so no contract v7). The promote-kill scenario still killed the caller on "GET /health", which verify no longer calls, so "kill at verify" silently never fired and the scenario failed with "exit 0, want it killed". The hub hook matches the path without the query string, so the new kill point is "GET /events".

Check: `bash tests/test_failover_scenarios_b_2126.sh` (promote-kill: killed at each of 8 steps).
