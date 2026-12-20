# 0113: auto-recall of notes: borrow the design, build our own (#1260)
<!-- Index: 0113 Auto-recall: borrow the design, build (#1260) -->

Status: accepted (manager review of the PR; nothing is installed, so no boundary change)

## Context
Plan [auto-recall-notes](../plans/auto-recall-notes.md) (#1147) needs lessons and decisions to appear in a Claude's context by themselves. Phase 0 asks: adopt lessons-learned or adr-kit, or build (rule 6).

## Options
- (a) Install lessons-learned (a PreToolUse hook over its own lesson store).
- (b) Install adr-kit (an ADR toolkit plus a skill).
- (c) Borrow their design, build a small stdlib tool and hook here.

## Choice
(c). Nothing third-party is installed, so there is no supply-chain review to run. Phases 1a to 2 of the plan build it.

## Why
- Our store is 680+ lessons and 100+ decisions in our own format; (a) and (b) expect their own file layout, so we would convert or run two stores.
- Both would add a dependency that runs inside every worker hook, with its own update and trust cost; the hook must stay under 200 ms and fail open, which is simpler to guarantee in code we own.
- The design parts worth keeping are plain ideas: match the command or path against the store, a size budget, no repeats, re-inject after compaction, superseded records marked. The plan already has them.
- Community opinion (Reddit, not official docs, see the plan): a keyword router with no model did as well as a model-based one; a hard cap with a "(trimmed)" marker keeps injected text small.
- Revisit (new record) if phase 3 data shows the keyword search is too noisy.
