# Lesson: an "idle" log line must count every reason a card was dropped, or the biggest cause hides (#1384)
Topics: workers general

On 2026-12-18 three workers idled and two alerts blamed the card filer. The real cause was a merge backlog: 48 of 51 worker-ok Queued cards already had an open PR (routes state review) and so left the pool. The idle line named only manager, blocked and parent cards, so the largest group was invisible. The line now starts with counts ("48 have open PRs (review)", "1 running elsewhere") and the queue-refill alert says "merge backlog" when open-PR cards outnumber running ones.

Check: when you write a "nothing to do" message, list where each candidate went and make sure the counts add up to the whole queue.
