# 0353: a short brief plus a verbatim gate, not a hand-written spec
<!-- Index: Decision 0353: spec brief and verbatim gate || #5008 -->
Topics: workers wiki-and-docs

Status: accepted (#5008)

## Context
The manager wrote 4 specs by hand (about 3 KB each, 2 refused by format gates first). Most of the text was its own RCA chain and evidence paths. The user asked for a spec-building agent, unless too much got lost in translation from memory.

## Options
1. Manager tells the agent in chat/prose. Loses facts: that is the worry.
2. The agent reads the whole manager session. Costs the context we want to save.
3. A brief file (5 parts, 1.5 KB cap) is the only handoff; a gate checks that the spec repeats every quote, evidence path and done-when item verbatim.

## Choice
Option 3, built in two PRs. This one: the format (wiki/howto/spec-brief.md), `tools/delegate --brief`, `modules/runner/spec_brief.py` and `tools/spec-brief-gate` with tests. Next: the spec agent step in start-planner-run.

## Why
A file and an exit code can be checked by machine; agent prose cannot. The size cap forces the manager to send decisions and paths, not a narrative. Verbatim matching is crude but cannot be fooled by a paraphrase that drops a path. The agent step touches a 2000-line file with its own retry and ledger logic, so it is a separate, reviewable PR.
