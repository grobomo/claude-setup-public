# Lesson: every place that writes code needs the same lint tools as CI, or CI becomes the linter (#880)

Remote workers on VPS2 had no shellcheck. Their tests passed locally, the PR went up, and CI's shellcheck step failed (PR 639 bounced twice on SC2034/SC2016 in a test file). Each bounce costs a full CI round (7-20 min) plus a fix run, for a warning a local `shellcheck` shows in a second.

The builder had ShellCheck only because `install-dev-tools.sh` was run on it by hand; nothing in `modules/vps-builder` put it on new servers. The toolchain drifted the moment a second kind of machine started writing code.

Fix: the role that makes worker accounts (`vps_remote_workers`) also installs the lint tools, from the same source as the builder (EPEL, same repo settings), listed in one var (`vps_worker_epel_packages`) so the next tool is one line.

Check: for every tool CI runs on a PR (`grep -h 'run:' .github/workflows/*.yml`), ask "does every machine that opens PRs install it from a script?" If one is only there by hand, add it to that machine's role.
