# Lesson: the three systemd podman box tests fail when CI runs them side by side, so they take one lock (#4473)

Topics: testing workers

A PR that touched `modules/vps-builder/` was the first to select the three box tests (dry_run_all, real_run, step10_leftovers) in CI, which runs 4 suites at once. All three failed at the guide's 5b box; each passed alone, and run together by hand they failed the same way. Earlier fix runs rebased and blamed a stale branch, which was wrong.

Fix: `tests/lib/systemd-box-lock.sh` (a flock on a fixed /tmp path) before `podman run` in each. Run together they now pass one after another (about 10 min for the last).

Check: run the three at once by hand; a green CI run only proves it if the PR touches `modules/vps-builder/`.

Still red after the lock (run on e8172cb): dry_run_all and real_run passed, step10_leftovers failed at 5b with no output, so the cause is not yet shown. That test now prints the last 15 lines of the 5b box on failure; read them in the next red run.
