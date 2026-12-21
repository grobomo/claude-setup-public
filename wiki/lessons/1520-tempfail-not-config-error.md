# Lesson: a swallowed error turns a network blip into a "config" failure (#1520)
Topics: deploy-and-services shell-and-scripts

Catching every exception and returning "" made a GitHub API blip look like "no repo: set CI_REPO", and the unit failed. Keep the error, and split the cases: tool failed -> exit 75 (TEMPFAIL, `SuccessExitStatus=75` in the unit); tool worked but gave nothing -> real config error (exit 2). Test both with a fake that fails and a fake that prints nothing.
