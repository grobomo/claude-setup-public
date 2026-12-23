# Lesson: route-start --split has no prompt-only mode; a test must stub the launcher (#2497)
Topics: testing router

`ROUTE_PROMPT_ONLY=1` stops a normal route-start before launch, but the split path (`--split CARD MAX`) goes straight to `launch()`. A first draft of tests/test_route_start_split_outbox.sh copied the env of tests/test_route_start_outbox.sh and so started a real `systemd-run ... as-worker` run (it died with the temp dir).

How to apply: a test that reaches a split start sets `AS_WORKER` to a stub that logs its args and `ROUTE_SCOPE=` (no systemd scope), then checks the log and the `split-N.prompt` file.

Also: when a value is "what the run read", save it when the run starts (here the Plan hash in the splits row), not when it ends: the card can change while the run works.
