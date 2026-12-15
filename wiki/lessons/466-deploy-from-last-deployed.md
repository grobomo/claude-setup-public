# Lesson: diff from what you last deployed, not from HEAD (#466)

deploy-main compared HEAD with the fetched commit. A manual `git pull` in the live tree moved HEAD first, so old == new and the tool exited: no checks, no service restarts. comms-app kept old code until a manual restart (seen 2026-12-14).

Rule: a deploy tool that reads state from the thing humans also change (the git HEAD) can be fooled by them. Store its own record of "last deployed" (state file deploy-last-commit.txt) and diff from that. First run with no file seeds it from HEAD.

Check: tests/test_deploy_main.sh "manual pull" cases fail on the old tool and pass on the new one.
