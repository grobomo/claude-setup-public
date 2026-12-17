# Lesson: a CI job that runs only on some changes needs a run on main too, or its failures land on unrelated PRs (#1042)

comms-app (take-screenshots.yml) had a path filter on both pull_request and push, so main was never measured. #1010 pushed two browser checks (#281, #956) over their limits and merged; the next PRs to touch the app (even the test harness only) failed with it.

**Lesson:** give a path-filtered job a main baseline: no path filter on push to main (the PR trigger may keep it), or a nightly run. A red job on a PR that did not change the code is the sign. Also: when a worker cannot run the browser check (exit 3), say so and keep the fix small and covered by a text test, so CI is the first real measurement.
