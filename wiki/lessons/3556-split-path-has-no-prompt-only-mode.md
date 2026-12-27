# Lesson: route-start --split ignores ROUTE_PROMPT_ONLY, so a test must stub the launcher (#3556)
Topics: workers

Running `route-start X --split N K` in a test with only ROUTE_PROMPT_ONLY=1 really started a worker (pids were printed). Stub AS_WORKER with a no-op script and set ROUTE_SCOPE='', then read ROUTE_OUT/split-N.prompt (as tests/test_route_start_split_outbox.sh does). Check the pids are gone after a slip.
