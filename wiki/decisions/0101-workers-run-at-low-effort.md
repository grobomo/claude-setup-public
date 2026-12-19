# 0101: worker runs start at low effort by default
<!-- Index: 0101: workers run at low effort by default || accepted (#1104) -->

Status: accepted 2026-12-17 (Claude; approach decisions are mine, see #72). Easy to undo.

## Context
The user asked on #72 to "reduce effort unless needed". `effortLevel` in
settings is ignored for this model. Docs (code.claude.com/docs/en/model-config,
cli-reference): `claude --effort LEVEL` sets it per session, also for
`claude -p`. #1089 added the flag behind ROUTE_EFFORT, off by default.

## Options
1. Leave it off until someone sets ROUTE_EFFORT=low in claude-wake.env.
2. Default to low for worker runs; ROUTE_EFFORT=off or empty turns it off (chosen).
3. Pick the level per card (labels). More code, no evidence yet that it is needed.

## Why
Worker cards are routine and each PR is reviewed, so a weaker first pass is
caught. A default needs no server edit. The manager session is unchanged.
Remote workers (worker-launch) are not covered yet (sudo drops env).

## Undo and compare
`ROUTE_EFFORT=off` in claude-wake.env. Compare worker read per reply and
replies per day in the private usage.md before and after; watch the fix-run
rate (quality).
