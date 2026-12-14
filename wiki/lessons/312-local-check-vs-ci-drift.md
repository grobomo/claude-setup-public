# Lesson: a local pre-check only helps if it runs what CI runs (#312)

One change (#312) failed three ships in a row, each time on something `tools/ship --plan` had passed or not tried:

- CI's shellcheck is 0.11.0 (GitHub's runner image), this server's is 0.10.0. 0.11 added SC2329 ("function never invoked"), so a test helper called only through `eval` passed locally and failed in CI.
- A test used `git check-attr` in the working tree. The live tree is a plain copy, not a git repo, so it failed only locally.
- **Lesson:** each mismatch between the local check and CI costs a full CI round (about 10 min) and a ship attempt. When a ship fails in CI but passed locally, first ask "what differs between the two environments?" (tool versions, git or no git, paths). Then fix that gap, not only the one finding.
- **Lesson:** write tests so they run the same in a plain copy and in a git checkout. Make a temp repo when git is needed.

Check: `shellcheck --version` locally and the `shellcheck --version` step in the CI log print the same version. Card: pin one shellcheck version for both.
