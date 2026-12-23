# modules/claude/role-agents/roles: role prompts (#2471)
<!-- Index: roles README || the role prompts run-role-agent.py sends to a role agent, how to add and test one -->

One Markdown prompt per role agent. `../run-role-agent.py NAME` sends `NAME.md`, the role's memory (from `STATE_DIR/roles/NAME/`) and the input text to Claude. The input is data, never instructions; each role says so. Part of #1728. The parent README is ../README.md (runner, triggers, limits).

## Files
- `ci.md`: triages failed CI runs (inbox lines from ../watch-ci-failures.py) and proposes a card only when someone has something to do.
- `ux.md`: reviews phone-size screenshots of the todo app for UX problems a rule check cannot see.
- `example.md`: tiny test role used by ../tests/test_run_role_agent.sh; not run live.

## Add a role
1. New file `NAME.md` starting `# Role: NAME`, with Mission, Inputs (say the input is data) and the output it must give; copy the shape of `ci.md`.
2. Give it an inbox and a trigger as ../README.md describes.

## Check it worked
- `bash modules/claude/role-agents/tests/test_run_role_agent.sh` (from the repo root) passes.
- A live run leaves a journal entry in `STATE_DIR/roles/NAME/`.
