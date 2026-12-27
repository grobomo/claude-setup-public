# 0140: Verify claims before posting them
<!-- Index: 0140 Verify claims before posting them || evidence gate + Haiku claim check on published replies (#1420 B10) -- proposed -->

Topics: workers testing
Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, tools/claim-gate:2); was proposed (2026-12-19, P0 #1420, phase B10 of [pipeline-rebuild-1420.md](../plans/pipeline-rebuild-1420.md))

## Context

The user on #1420 (2026-12-19): "make another rule to always verify claims before making them? I'd rather wait a few minutes for you to check and then answer, rather than answer first and check later. Can you enforce this with hooks? Maybe a haiku agent can scan for claims without citations listed and flag them for you, and block you until you cite a claim and the haiku model opens your citation to scan and verify it actually provides proof. I'd rather things move slowly and correctly than fast and uncertain."

Rule 3 of the global instructions already says "cite and verify", but nothing enforces it. Rules written in instructions drift in long sessions (community report: [r/ClaudeAI 1yobmvr](https://reddit.com/r/ClaudeAI/comments/1yobmvr/), opinion, not docs).

## Options

1. Instructions only (reword rule 3). Cheapest; already shown not to hold on its own.
2. A `prompt` Stop hook on every turn end ([hooks docs](https://code.claude.com/docs/en/hooks)). Judges chat text, which the user does not read; costs a model call per turn; cannot open sources.
3. An `agent` hook that opens sources itself. Experimental per the docs.
4. A gate on published replies only (secretary say/done, review-notes): a script checks that cited evidence exists, then Haiku pairs each claim with its evidence and judges the loaded evidence.

## Choice

Option 4, in two cards (B10a evidence gate, no model; B10b Haiku claim check), plus the reworded rule 3.

## Why

- GitHub is where the user reads (calibration 2026-12-08); the chat is a log. Gating there checks what matters and costs one check per reply, not per turn.
- A script that loads the evidence and hands it to Haiku as data does what the user asked ("opens your citation ... verify it actually provides proof") without the experimental agent hook type.
- Fails closed (error or timeout refuses), with the logged break-glass flag from B6 as the only way out, so it cannot silently pass or loop forever.
- The user accepts slower replies: "slowly and correctly". Target p95 under 60 s added per reply.

## Prior art

Seen in search snippets only, not vetted under rule 6: [veltiq/groundtruth](https://github.com/veltiq/groundtruth), [vnmoorthy/groundtruth](https://github.com/vnmoorthy/groundtruth), [spyrae/truthguard](https://github.com/spyrae/truthguard). The B10b worker vets them first and reuses one if it fits.
