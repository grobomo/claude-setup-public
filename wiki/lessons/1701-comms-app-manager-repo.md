# Lesson: a shared resolver that reads its own config (board.env) can disagree with the app's env, so check which repo it calls "worker" before reusing it (#1701)
Topics: comms-app testing board-and-github

`board_repo.resolve_bare()` takes the worker repo from env REPO or board.env, not from the comms app's COMMS_REPO. My first version called it: with COMMS_REPO unset (test_watching.py) the real board.env leaked in and a bare #N got a 409. The pre-push run caught it, not my own test. Fix: take only `manager_repo()` from board_repo and apply the same rule (in both repos: refuse) to COMMS_REPO in the app. Also: return a tri-state ("w", "m", "") instead of a repo string, so an empty repo is never read as "refuse".
