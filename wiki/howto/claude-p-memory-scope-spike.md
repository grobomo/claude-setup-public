# Does a per-run memory scope work under claude -p (#2736)
<!-- Index: Per-run memory scope under claude -p (#2736) || autoMemoryDirectory spike, unverified -->

Tool: `tools/spike-claude-p-memory-scope` (stub test: tests/test_spike_claude_p_memory_scope.sh). Claude Code 2.1.332. Plan: master plan section 6.5 and section 16 (open checks).

## Method

Two `claude -p` runs per case with different `CLAUDE_ROLE` and `TASK_ID`. Run 1 saves a secret word to auto memory. Run 2 is asked for it. Cases: `env-only` (one shared memory dir, only the env vars differ) and `settings-key` (a separate dir per run, set with `--settings '{"autoMemoryDirectory":...}'`).

## Result

Real output, 2026-12-24, Claude Code 2.1.332, run logged in as the manager account with `--setting-sources local`:

```
env-only: sees=yes files=2
settings-key: sees=no files=2
```

So the answer, for that account only: setting `CLAUDE_ROLE`/`TASK_ID` alone does not separate memory (run 2 sees run 1's note); the `autoMemoryDirectory` settings key does. Worker accounts: Run 2026-12-26, role worker, claude 2.1.332, in `bash -lc` (login shell, `CLAUDE_CODE_OAUTH_TOKEN` set there; a plain shell had it unset and the check skipped). `tests/live/check-worker-memory-scope.sh` (#2780, #2781) printed `control: sees=yes files=2`, `env-only: sees=no (default memory dir)`, `settings-key: sees=no files=0`, `ok: settings key keeps the marker out`; exit code 0 (#3263).

An earlier run on a worker account (no login) printed `sees=unverified files=0` for both cases.

## What the docs say (not evidence of behaviour)

Claude Code docs, "How Claude remembers your project" (code.claude.com/docs/en/memory): each project has its own memory dir `~/.claude/projects/<project>/memory/`, derived from the git repo. `autoMemoryDirectory` in settings (any scope, including `--settings`) moves it. `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1` or `autoMemoryEnabled: false` turns it off. The docs name no role or task scope: `CLAUDE_ROLE` and `TASK_ID` are our variables, so they should limit nothing by themselves. Expected, once a login exists: `env-only` yes, `settings-key` no.

## Unproven

- Whether the settings key works for the worker accounts: only the manager account has a measured result. The #2780 check has three runs (control, env-only, settings-key). It exits 2 (inconclusive) if the control run does not see the marker, 1 if settings-key sees it, 0 with `ok:` if it keeps it out. Closed 2026-12-26 (#3263): exit 0 under a logged-in worker account, so the fallback is not needed. It was to be closed by a run of it under a logged-in worker account; the Phase 4 fallback (`ulimit -v` plus `timeout`) is needed only if it exits 1.
- Whether auto memory is written under `-p` at all.
- Whether the key stops a run reading another dir by path (it only moves the default dir).

## Recommendation

The runner should give each run its own `autoMemoryDirectory` through `--settings`, and not rely on the env vars. Treat that as a hypothesis until the logged-in run says `settings-key: sees=no`.
