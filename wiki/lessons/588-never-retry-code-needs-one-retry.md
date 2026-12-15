# Lesson: a "never retry" exit code needs one retry plus an alert (#588)

The router treated review exit 3 (a transient failure) as final: the PR sat stuck with only a log line, and nobody knew (see #585). Never-retry is too strict, since many failures pass on a second try. Retrying forever is worse: it hides a real fault and burns tokens. Rule: retry once after a delay, then give up loudly ("gave up after 2 runs (rc 3); review by hand") so a person is told. Count old stored rows as one run, so cases already stuck get their retry.

Check: `tests/test_route_cards_to_workers.sh` covers one retry, the final give-up, and old rows. Setting REVIEW_TRIES from 2 to 1 makes tests fail.
