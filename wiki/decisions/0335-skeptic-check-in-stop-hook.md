# 0335: Be skeptical, prove with evidence: a check in the manager Stop hook (#4709, part of #1728)
<!-- Index: 0335 Skeptic check in the Stop hook || agreement without a check and research without Checked:/Dissent: are blocked -->
Topics: workers testing

Status: accepted (built in #4709).

## Context
The user's rule for the manager (chat 2026-12-31): be skeptical of information from any source, online or from the user; if a claim is untrue, prove it wrong with evidence instead of agreeing; do the same with Reddit and web research; but do not ignore good advice out of arrogance, be curious and humble, and be confident once the evidence holds beyond reasonable doubt. It is a new principle, not a correction of a fault, so there is no RCA. Global rule 3 ("enforce principles") asks for an automatic check, not only a memory note.

## Options
- (a) A memory note only. Cheap; nothing stops a turn that says "you're right" with no check. Rejected: this is the failure the rule exists for.
- (b) A Haiku judge rule (`stop-rules/*.yaml`). The judge sees only the reply text, not whether a tool ran after the user's chat, so it cannot tell a checked agreement from an unchecked one.
- (c) A deterministic script in the Stop hook that reads the transcript (which tool calls ran after the user's last chat) and the reply text. Chosen.

## Choice
`modules/claude/continuous-work/skeptic-check.py`, called first by `keep-working-on-stop.py`. It fails open on any error. Two checks:
1. Agreement: the user's last chat makes a statement (not only a question), the reply opens with agreement words, and no checking call (Bash, Read, Grep, Glob, WebSearch, WebFetch, Agent) ran after that chat: block with "check the claim first, or say plainly it is unchecked". A reply that says "unchecked" passes. A `tools/delegate` command that repeats "the user said X" with no check before it is blocked the same way (a delegate command is not a check).
2. Research gate: the turn ran WebSearch, WebFetch or the Reddit reader and the reply recommends something: it needs a "Checked:" line (each adopted claim tested against docs, code or command output here, or labelled unverified) and a "Dissent:" line (the strongest counter-argument and why it is or is not taken). Dissent is the "do not ignore good advice" half of the rule.

## Why
The check looks at facts the model cannot talk its way around (tool calls in the transcript), so it is cheap and testable. Both halves of the rule are covered: a check is required before agreeing, and a dissent line is required so good advice is weighed, not dropped.

## Limits (known, accepted)
- It is a heuristic: agreement is matched only in the opening words of the reply, and a "claim" is any statement-like chat of 40+ characters. A false block costs one more turn; a miss is no worse than before.
- A check call proves that something ran, not that it tested the claim. The reviewer reads the evidence.
- Research done in a delegate or worker is not seen; the gate covers the manager's own web research.
- The research for this record (Reddit, Stack Exchange on sycophancy checks) was asked via the PR's Reddit-query lines; the answer is a PR comment and may change the heuristics in a follow-up.
