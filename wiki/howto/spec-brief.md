# How to hand a job to the spec agent with a brief (#5008)
<!-- Index: Spec brief: a short decision brief instead of a hand-written spec || #5008, decision 0353 -->
Topics: workers wiki-and-docs

A full spec costs the manager about 3 KB of context, mostly the RCA chain and evidence paths from its own investigation. A cold agent loses exactly those. So the manager writes a **brief** (at most 1.5 KB, ASCII) and a spec agent writes the spec from it. The brief, not memory, carries the facts.

## Format
One file, five parts, each starting a line:

```
Quote: "the user's exact words" (chat 2027-01-01 10:00:00 CST)
Decision: 3-5 lines: what to build and why
Evidence:
- /kept/path/one.log
- /kept/path/two.md
Tried: what was tried and failed (so the agent does not repeat it)
Done when:
- one checkable item per line
```

Evidence paths are kept files (absolute, must exist). Code lines are not in the brief: the spec agent looks them up itself.

## Use
1. `tools/delegate --brief FILE` checks the brief (size cap, all five parts, evidence files exist) and queues a draft row carrying it (`"brief": true`). Exit 2 and no row when it fails.
2. The spec agent reads the brief and the evidence files and writes `Plan: .. Step N: .. Files: .. Done when: ..` (plus `RCA:` for a fix).
3. Before the spec is filed run `tools/spec-brief-gate BRIEF SPEC`. It passes only if every quote, evidence path and done-when item of the brief appears in the spec word for word (whitespace folded), the spec is a full spec (delegate_spec) and the RCA gate passes. A miss prints one line per missing item. One retry; then the key goes back to the manager with those lines.
4. The manager sees only "dl-KEY carded #N" or the miss list.

## Status
Built in #5008: the format, `delegate --brief`, and the gate. Not yet built: the spec agent step in `modules/runner/start-planner-run` (run the agent on a brief row, gate, retry once, file the card, else return the key with a watch note). See decision 0353.

Source: r/ClaudeCode: a handoff should say what was tried and failed; coordinators should check files and exit codes, not agent prose.
