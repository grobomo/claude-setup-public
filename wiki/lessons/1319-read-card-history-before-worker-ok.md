# Lesson: read a card's history before handing it to workers; "Queued with no worker-ok" often means done, waiting on the user, or too big (#1319)
Topics: workers board-and-github

With three workers idle, I relabeled several manager-labeled Queued cards `worker-ok` to refill the queue. Three of them were wrong and had to be reverted:
- #964 was already built and held an open ok/problem ask to the user. It belonged in Verify, not with a worker.
- #1154 was already done by another card's merged PR.
- #1138 had failed twice on a worker without a PR. It needed a smaller split, not a third try.

The label alone does not tell you why a card sits in Queued. Its comments do: an open ask, a "DONE ALREADY" note, a router failure note, or a linked merged PR.

Check: before adding `worker-ok`, read the card's last comments and search merged PRs for its number (`gh pr list -s merged --search "#N"`). Hand it over only if none of these apply: open user ask, done elsewhere, two or more failed runs (split it first).
