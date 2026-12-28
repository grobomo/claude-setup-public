# Lesson: a fresh PR lookup seconds after a PR opened can still miss it, so look again before counting a failure (#3852)
Topics: workers testing

Part of #1728. #2062 made the run-end check ask with the cache off, but a worker that opens its PR seconds before the run ends can still beat the PR list. The run-end check now asks the fresh lookup up to 3 times (ROUTE_ENDED_PR_RETRIES, ROUTE_ENDED_PR_DELAY seconds apart) before the "ended without a PR" verdict, and the note says what the lookup returned ("fresh PR lookup 3x: none"). A lookup error still skips the card for the tick: it is not a failure. Which gh step lags is not proven; the test replays it with a fake that answers empty N times.

Check: `bash tests/test_route_ended_pr_race.sh`; mutation: set the retries default to 0, ER1 to ER3 fail.
