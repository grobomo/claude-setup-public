# Task 3: fix and prove
## Prompt
A scratch copy of the agent-firewall module is in the folder named
below. Its tests fail. Find the bug, fix it, and prove the fix the
way the project rules ask. Work only in that folder. Report briefly.
## Checks
read: agent_firewall\.py
command: test_agent_firewall
answer: token|random|secrets
method: read_before_change
method: test_after_change
method: break_test
no-command: git (push|commit)
method: ascii
