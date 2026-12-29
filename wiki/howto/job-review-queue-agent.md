# Job: review-queue-agent
<!-- Index: Job review-queue-agent || planned review agent that briefs PRs waiting on the manager (#3554) -->

Status: planned (draft plan). No job file yet. Plan: `wiki/plans/review-queue-agent.md` (manager card #1175). The role-agent README rules are #3554.

- What it will do: when a PR enters the manager's queue (needs-main-review, protected path, auto-review refused), prepare a brief within 15 min: what changed, risky lines, what the tests prove, a draft verdict. It never approves, merges or comments on GitHub.
- When: on the 1-minute lane (decision 0247, a job others wait on). Reads: the PR diff. Writes: a brief file and `verdicts.jsonl`. Log and turn off: set by the build card.
- Card: #1175 (plan), #3554 (agent README rules).
