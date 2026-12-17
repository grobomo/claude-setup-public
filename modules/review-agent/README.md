# review-agent: briefs for PRs that wait on the manager

Status: planned, not built yet. Plan: [review-queue-agent](../../wiki/plans/review-queue-agent.md) (#1175).

When a worker PR needs the manager (needs-main-review, protected path, auto-review refused), a read-only Sonnet agent writes a brief: what changed, risky lines, what the tests prove, a draft verdict. The manager decides; the agent never writes to GitHub.

This folder is protected (CODEOWNERS and the auto-review guard): a PR that changes the reviewer goes to the manager.

First-time steps: added by the build cards (runner `brief-manager-pr`, its timer and prompt).
