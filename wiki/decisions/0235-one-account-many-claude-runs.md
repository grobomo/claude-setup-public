# 0235: one login per role for parallel claude -p runs (#3385)
<!-- Index: 0235 One login per role for parallel claude -p runs || draft -->

Topics: workers
Status: draft

## Context
Parallel `claude -p` runs need logins and memory. See [research](../research/2026-12-26-one-account-many-claude-runs.md).

## Options
1. One login for all runs.
2. One login (config dir) per slot or project.
3. One login per role, a long-lived token for the pool.

## Choice
Option 3. Per-run `autoMemoryDirectory`; lessons shared through git.

## Why
Per-slot logins add renewals and share nothing. One shared credential file risks the refresh race; a token in the environment avoids writing it. Split a config dir only if re-login failures appear. Unproven: rate-limit ceiling per login.
