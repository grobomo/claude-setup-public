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
Reddit: asked via broker (see the PR body). Not yet checked: community counts. Open: tune the word list from the hook log.
