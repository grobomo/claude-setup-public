# Lesson: a deploy that only installs NEW units never runs an installer's upgrade steps (#1886)
Topics: deploy

An installer edited to disable old timers does nothing on live hosts unless something re-runs it. deploy-main now re-runs a changed `install*.sh` once (opt out with a line `# deploy-rerun: no`). Keep installers idempotent: they run on every change, not only on first install.
