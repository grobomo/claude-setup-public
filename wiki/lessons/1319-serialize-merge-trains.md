# Lesson: run one merge train at a time; parallel trains keep moving main under each other (#1319)
Topics: git-and-github deploy-and-services

A merge train updates a PR's branch, waits for CI, then merges. Merging needs CI to have run on the current main ("main moved" otherwise). On 2026-12-18 two trains ran at once. Each merge by one train moved main while the other was waiting on CI, so PRs 1025 and 1046 failed all three tries with "main moved".

Fix: the train script takes a lock (`flock`) around each PR, from update-branch to merge, so all trains share one slot. Other trains wait their turn instead of racing.

Check: `pgrep -af 'train.sh [0-9]'` before starting a train. If one runs, queue behind it or rely on the lock. In a train log, "main moved" on many PRs in a row means something else is merging at the same time.
