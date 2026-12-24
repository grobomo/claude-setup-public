# Can a hook trigger the 70k handoff under claude -p: spike result (#2735)
<!-- Index: Can a hook trigger the 70k handoff under claude -p (#2735) || spike result with a real logged-in run, rerun after a Claude Code update -->

Master plan section 16 (#1728) listed "whether a hook can trigger the 70k-token handoff under `claude -p`" as unverified. The earlier spike report (wiki/reports/rebuild-spike-1728.md, item 3) answered it with a mock model only. This page records a real, logged-in run.

Stated result: yes

## How it was tested
`tools/spike-claude-p-handoff` runs one `claude -p` call in an empty temp dir with `--setting-sources local` (keeps the user's hooks out) and a temp `--settings` file with two hooks, PostToolUse and Stop. The hook reads `transcript_path` from its stdin JSON, sums the last assistant message's usage (input + cache read + cache creation tokens), appends that to a marker file, and on PostToolUse at LIMIT tokens or more prints `{"continue": false, "stopReason": "handoff ..."}`. The prompt asks for two `Bash(true)` calls; if the stop works, the second never runs. LIMIT defaults to 1, so a tiny run crosses it: a real 70k run costs far more, and the hook does the same comparison at any limit. The script prints `result: yes` (context read and run stopped), `partly` (context read, no stop) or `no` (context not read).

Commands:

```
tools/keep-output tools/spike-claude-p-handoff
LIMIT=10000000 tools/keep-output \
  tools/spike-claude-p-handoff
```

## Result (2026-12-24, Claude Code 2.1.332)
Kept output (`~/.local/state/claude-setup/kept-output/20261224-125819-s51y1O.txt`), pasted unchanged:

```
$ tools/spike-claude-p-handoff
claude: 2.1.332 (Claude Code)
date: 2026-12-24
limit: 1
claude -p exit: 0
terminal_reason: hook_stopped
PostToolUse calls: 1
hook read context: yes (16319 tokens)
handoff stop: yes
result: yes
exit: 0
```

Control with a limit no run reaches (`20261224-125825-2C6THv.txt`): `terminal_reason: completed`, `PostToolUse calls: 2`, `hook read context: yes (16317 tokens)`, `result: partly`. So the stop came from the limit check, not from something else.

Reading it:
- Yes: a PostToolUse hook can read the context size (from the transcript; no hook input carries a token count) and end a logged-in `claude -p` run with exit 0 and `terminal_reason` "hook_stopped". The runner then starts a fresh run from the handoff. This matches the mock result and `modules/hooks/context-size.py` (#1777).
- An empty `claude -p` run in an empty dir already holds about 16k tokens (system prompt and tools).

## What stays unproven
- A real run that grows to 70k: not run (cost). The comparison is the same at any limit, but the token count near 70k was not observed live.
- That the model writes a good handoff before the stop: the hook only stops the run; writing the handoff is the run's own job (or the runner's).
- `--no-session-persistence`: no transcript, so the hook cannot read the size (report item 3, caveat 1). Not rerun here.
- The Stop hook was installed but is not used for the decision.

## Rerun
After a Claude Code update, run the commands above and update this page (output, `Stated result:`) if a line changes. One call costs a few cents of usage. `tests/test_spike_claude_p_handoff.sh` fails if `Stated result:` and the pasted `result:` line differ.
