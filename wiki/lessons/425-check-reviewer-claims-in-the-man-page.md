# Lesson: check a reviewer's factual claim before acting on it (#425)

The auto-review of PR 213 said `runuser -u USER` keeps the caller's HOME, so `git config --global` run as root would write root's ~/.gitconfig. It asked for `env HOME=...` and a test change. `man runuser` (DESCRIPTION) says the opposite: by default runuser sets HOME and SHELL (plus USER and LOGNAME when the target is not root). The PR was right as written, and CI (which runs as root) passed the commit check as the target user.

Pattern: a review finding that rests on a fact about a tool ("X does not reset Y") is a claim to verify, not an instruction. Check the man page or run the tool. Then answer on the PR with the source, so the worker does not "fix" correct code.

Check: `man runuser | col -b | grep -n HOME` shows line 26-27 of DESCRIPTION.
