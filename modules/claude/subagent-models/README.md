# claude/subagent-models

Cheaper subagents for every worker (#246). Plan:
wiki/plans/subagent-model-rules.md.

- `install-subagent-models.sh`: run as the account itself. Adds the
  Haiku `scan-files` agent (read-only) and sets
  `CLAUDE_CODE_SUBAGENT_MODEL=sonnet` in settings.json.
- `scan-files.md`: the Haiku `scan-files` agent definition that the
  installer copies to ~/.claude/agents/.
- `worker-rules.md`: the shortened rules block (see Rules below).
- `tests/`: fakes only.

`tools/report-subagent-models` tallies agent type x model that
  really ran; flags Opus and rule breaks. Runs inside the usage
  report timer; its section lands in wiki/usage.md.

## Rules (task -> model)

- Read or summarize a web page, Reddit: Haiku (web-fetch).
- Grep or read many files, logs: Haiku (`scan-files`).
- Multi-step research, code search: Sonnet (general-purpose).
- Mechanical judges: Haiku (`claude -p`).
- Code, plans, decisions, security review, anything shipped: main
  model, no subagent.
- Do not use Explore: on subscription accounts it runs on Opus.

The same list, shortened, is `worker-rules.md`. `tools/sync-worker-rules
--fix USER` appends it to the worker's ~/.claude/CLAUDE.md (mine plus
this block); `tools/setup-worker-account` step 6 runs it, and
deploy-main re-runs that when the block changes. Nothing to add by hand.

## First-time steps

    sh install-subagent-models.sh
    cd ../../../tools
    python3 -I report-subagent-models

Undo: delete ~/.claude/agents/scan-files.md; restore
settings.json.bak-subagent-model.
