# Lesson: a hook's GIT_DIR leaks into child tests, so the runner clears git's repo env vars (#1310)

Git hooks run with GIT_DIR (and friends) set. Any test that runs `git init` in a temp dir then acts on the real repo instead. Fix once in the runner, not per test: drop every name from `git rev-parse --local-env-vars` from the suite env (with a fixed fallback list).

Check: run a fixture suite with GIT_DIR pointing at a scratch repo and assert the scratch repo is unchanged.

Topics: workers testing
