# Lesson: the review's secret regex also hits variable names, so a root-pinned script keeps its hash (#4846)
Topics: security workers

Auto-review of PR 4225 (head 948a829) listed two files for "has a secret or home-path shape" (SECRET in tools/review-worker-pr:85). Both are false positives: no secret or home path is in them.

- modules/deadman/write-deadman-github-token:25 `[[ $token =~ ^[A-Za-z0-9_.-]+$ ]]` matches `(token)\s*[=:]` (the name `token` then `=~`). Line 10 `die() { echo "write-deadman-github-token: ...` matches `token:` (the script name in a message).
- modules/pain/scorer/install-scorer-token.sh:7,36,37 name the prefix `github_pat_` (a check that the input looks like a fine-grained token, no value). Line 48 `TOKEN=` clears the variable.

Reshaping them would change their sha256, which wiki/queue/1970.steps pins for gsu-file. The regex should learn to skip these shapes: tracked in #4785 (dl-aa76d6e3).

Check: `grep -nEi 'gh[pousr]_[A-Za-z0-9]{10}|(token|password|secret)\s*[=:]' FILE` and read each hit.
