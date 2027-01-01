# 0336: Stop hook enforces skepticism in code (#4715, dl-39e590a9)
<!-- Index: 0336 Skeptic Stop checks || agreement needs a tool check; research needs Checked: and Dissent: -->
Topics: workers security

Status: accepted.

## Context
The user (2026-12-31) asked me to be skeptical of every source, the user included: prove a claim wrong with evidence instead of agreeing, but do not ignore good advice. A memory note alone is a stopgap (global rule 3, "Enforce principles").

## Options
- a) A new yaml rule for the Haiku Stop judge. Cheap, but the judge reads only the reply text, not the tool calls, so it cannot tell "checked" from "not checked".
- b) Python check in the Stop hook, which reads the transcript tail (as `turn_commands` does). Deterministic, testable with fixtures.

## Choice
b): `skeptic_stop.py`, called from `keep-working-on-stop.py`. Three checks, each asked once per turn (a second stop with `stop_hook_active` passes, so it can never trap a turn):
1. Agreement words ("you are right", "good catch", "agreed", "correct", "yes,") answering a user chat that is a statement (5+ words, not a question), with no Bash/Read/Grep/WebSearch/WebFetch/web-fetch call after it, and no "unchecked" in the reply.
2. A Bash command containing "the user said" with no earlier check call.
3. Reply names a community/web source and recommends, but lacks a `Checked:` line or a `Dissent:` line.

## Why
Wording heuristics are crude (false positives are possible), so the block only asks once and offers the way out: say plainly it is unchecked. The cost of a wrong block is one extra line; the cost of silent agreement is a wrong decision.

## Research (rule 7)
Community opinion, not official docs (Reddit via broker, 2 queries, 3 threads each, #3032):
- r/ClaudeAI "Stop hook to verify claims": one commenter (Sun77177, score 1-2, a single source) runs a Stop hook that sends the turn back on a non-zero exit, and treats a timeout as red. Same shape as choice b). Three commenters (score 1 each) converge on a failing repro or fixture first; our fixture test does that.
- "How do we know the data supports this?" (OHotDawn, score 1) is the human form of the Checked: line. Dissent in the same thread (muchstuff, score 0): failures are not AI-specific. Weak evidence, noted.
- A hook beats a setting: in the attribution thread (score 82) the in-tool setting failed and a git hook caught it (shoumikgoswami, score 13). That supports enforcing in code, not in a memory note.
- r/LocalLLaMA sycophancy query: off target (no thread on sycophancy); no count drawn from it.
- No seller or bot accounts seen. Counts are low (1-2 sources per idea), so they support the choice but do not prove it.
No change to the design. Open: tune the word list from the hook log.
