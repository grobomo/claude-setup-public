# Lesson: a stopped train orphans its approved PRs
Topics: workers deploy-and-services

A merge train is a systemd user unit holding a list of PRs. Stopping the unit (or its chain predecessor failing) drops the rest of the list: those PRs stay approved but nothing merges them, and nothing says so.

- Before stopping a train, note its remaining PRs (`systemctl --user show -p ExecStart UNIT`) and re-queue them.
- When a PR sits approved and CLEAN for hours, check it is in some train before anything else.
