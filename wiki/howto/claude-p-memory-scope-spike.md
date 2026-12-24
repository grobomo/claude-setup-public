# Does a per-run memory scope work under claude -p (#2736)
<!-- Index: Per-run memory scope under claude -p (#2736) || autoMemoryDirectory spike, unverified -->

Tool: `tools/spike-claude-p-memory-scope` (stub test: tests/test_spike_claude_p_memory_scope.sh). Claude Code 2.1.332. Plan: master plan section 6.5 and section 16 (open checks).

## Method

Two `claude -p` runs per case with different `CLAUDE_ROLE` and `TASK_ID`. Run 1 saves a secret word to auto memory. Run 2 is asked for it. Cases: `env-only` (one shared memory dir, only the env vars differ) and `settings-key` (a separate dir per run, set with `--settings '{"autoMemoryDirectory":...}'`).

## Result

Real output on a worker account, 2026-12-24 (the account has no login, so no run reached the model):

```
env-only: run2-sees-run1=unverified-not-logged-in memory-files=0
settings-key: run2-sees-run1=unverified-not-logged-in memory-files=0
```

So the answer is: NOT PROVEN. `claude -p "say ok"` on this account prints "Not logged in", the same limit as #2717 (wiki/howto/claude-p-run-caps.md).

## What the docs say (not evidence of behaviour)

Claude Code docs, "How Claude remembers your project" (code.claude.com/docs/en/memory): each project has its own memory dir `~/.claude/projects/<project>/memory/`, derived from the git repo. `autoMemoryDirectory` in settings (any scope, including `--settings`) moves it. `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1` or `autoMemoryEnabled: false` turns it off. The docs name no role or task scope: `CLAUDE_ROLE` and `TASK_ID` are our variables, so they should limit nothing by themselves. Expected, once a login exists: `env-only` yes, `settings-key` no.

## Unproven

- Whether run 2 sees run 1's memory in either case (needs a logged-in account, a few cents: run the tool there and replace the two lines above and in the test).
- Whether the settings key works for the worker accounts: only the current account was tried, and no sudo was used to try the others.
- Whether auto memory is written under `-p` at all.
- Whether the key stops a run reading another dir by path (it only moves the default dir).

## Recommendation

The runner should give each run its own `autoMemoryDirectory` through `--settings`, and not rely on the env vars. Treat that as a hypothesis until the logged-in run says `settings-key: run2-sees-run1=no`.
