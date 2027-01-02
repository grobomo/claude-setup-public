# 0355: research by one background agent with a self-check gate
<!-- Index: 0355: research agent || #5051, part of #4834 -->
Topics: workers testing

Status: accepted 2027-01-02 (manager, on merge of PR 4407); was proposed 2027-01-02 (claude5, card #5051; manager accepts on merge). Plan: [research-agent](../plans/research-agent.md).

## Context
Rule 7 research was done by hand in the manager's context: thin (one subreddit, no Stack Exchange) and costly in tokens.

## Options
1. Keep the reddit skill and add a manager checklist. Cheap, but the manager still reads web results and can skip steps.
2. One research skill (forked Sonnet) that runs parallel lanes, with a mechanical gate on its output file.
3. A separate service or script outside Claude. More code, and it cannot use the reader and web tools the skill already has.

## Choice
Option 2. The gate is code (`research-gate`), not a prompt, so "5 threads, links, counted independently, 4 KB" is tested, not hoped for. The stop hook accepts a passing file, so a checked file replaces hand-typed Checked:/Dissent: lines.

## Why
Follows the Anthropic multi-agent research pattern (wide then narrow, parallel lanes, citation check). Keeps the caller's context small. No third-party code is added, so wiki/inventory/dependencies.md is unchanged.

## Consequences
The gate checks shape, not truth: a made-up link passes. Mitigation: the agent prompt requires the lane to open each link; the manager spot-checks the top claim. A later card can add a link-fetch check.
