# Lesson: a live check is a quick look; a full test file there always times out and proves nothing (#2097)
Topics: testing deploy

Router PRs named tests/test_route_cards_to_workers.sh as their live check. On the deployed host it hit the 300 s limit every time, so a real failure looked the same as a slow host. Live check lines should take under 60 s: a grep on the live file or one fast test. The full suite belongs in CI and the pre-push hook. `tools/run-live-checks --lint` now warns about it.
