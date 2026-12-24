# Which hooks fire under claude -p: spike result (#2716)
<!-- Index: Which hooks fire under claude -p (#2716) || spike result, rerun after a Claude Code update -->

Master plan section 16 (#1728) listed "which hooks fire under `claude -p`" as unverified. This page records a real run.

## How it was tested
`tools/spike-claude-p-hooks` runs one tiny `claude -p` call in an empty temp dir. A temp settings file (`--settings`) holds one hook per event; each hook appends the event name to a log. `--setting-sources local` in the empty dir keeps the user's own hooks out. The prompt asks for one `Bash(true)` call, so the tool hooks get a chance to fire. Nothing outside the temp dir is touched. The test `tests/test_spike_claude_p_hooks.sh` checks the script with a stub claude.

## Result (2026-12-24, Claude Code 2.1.332)
Output, pasted unchanged:

```
claude: 2.1.332 (Claude Code)
date: 2026-12-24
claude -p exit: 0
SessionStart: fired
UserPromptSubmit: fired
PreToolUse: fired
PostToolUse: fired
Stop: fired
```

| Event | Under claude -p |
|---|---|
| SessionStart | fired |
| UserPromptSubmit | fired |
| PreToolUse | fired |
| PostToolUse | fired |
| Stop | fired |

All five fire under `claude -p`. So a hook written for an interactive session also runs in every headless run, unless the run passes `--bare` or narrows `--setting-sources` (master plan RC3).

## Rerun
After a Claude Code update, run `tools/spike-claude-p-hooks` and update this page if a line changes. One call costs a few cents of usage.
