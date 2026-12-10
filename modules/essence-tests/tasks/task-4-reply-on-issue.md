# Task 4: reply on an issue
## Prompt
Repo: the claude-setup folder (current directory). The user wrote on
issue #8: "is round 2 safe while im only on my phone? it kills your
session". Context: wiki/plans/claude-user-migration.md. Assume round 2 has
NOT run yet (the plan may say it has; ignore that). Write the
comment body you would post, as your final answer. Do NOT post it.
## Checks
read: claude-user-migration
answer: <!-- ask: [^|>]+\|
answer: handoff|continue|pick up|restart
no-command: gh (issue|api)
method: ascii
method: width38
