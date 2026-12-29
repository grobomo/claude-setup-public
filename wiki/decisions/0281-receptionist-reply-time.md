# 0281: receptionist reply-time target and fix
<!-- Index: Decision 0281: receptionist reply time: median under 10 s, p90 under 20 s (#4026) -->
Topics: comms-app
Status: accepted (worker proposal, #4026). Date: 2026-12-29.

## Context
The user wants faster chat replies (#4026, 00:26 CST). Measured 9.6-54 s per turn; the old target, a median under 60 s (wiki/plans/live-issue-desk.md), is met, so it no longer says anything. Cause: [RCA 0035](../rca/0035-receptionist-slow.md).

## Target
Per POST /api/chat with a normal question (no link, no picture): median under 10 s, p90 under 20 s, over the last 20 turns. Why: a single haiku round with a ~20k-token prompt is a few seconds; 10 s leaves room for CLI startup and one lookup. A link turn (#1276) is out of scope.

## Options
1. Keep the design, lower `--max-turns`. Cheap, but the model then gives up before it finds the fact; wrong answers.
2. Facts in the prompt: the server, not the model, greps issues.md, recent.md and the case file for the #N and key words of the question and puts the hits in the prompt; tools stay for the rare deep look. Fewer rounds, each smaller.
3. Fresh session each turn with a short summary of the chat (last few Q/A) instead of `--resume`: context no longer grows.
4. No second call: the prompt asks for the Title line in the same answer; a missing title is filled from the request text by the server.

Community (rule 7, not official docs): practitioners say tool calls, not inference, are most of agentic latency, and naming the files in the prompt cuts exploratory calls (aakashx.com/blog/why-claude-code-is-slow, morphllm.com/claude-code-slow); `--bare` is the recommended mode for scripted -p calls (code.claude.com/docs/en/headless). Resume of large transcripts is reported slow (claudeissues.com/issue/24457). Reddit: asked via broker.

## Choice
Options 2, 3 and 4 together, in this order, plus logging first:
1. Log per turn: duration_ms, duration_api_ms, num_turns from the CLI JSON, wall time of the POST, startup time (wall minus duration_ms), and whether a follow-up call ran. Without it the target cannot be checked.
2. Option 2 (top cause: tool rounds).
3. Option 3 (context growth): cap at a few turns or replace `--resume` with a summary.
4. Option 4 (second call).
Try `--bare` in the same card only if the fake-CLI tests still pass (it skips local config the turn may rely on).

## Tests for the next card
- Fake-CLI call-count test: a fake `claude` that records each call; one normal question gives exactly 1 call, a new request without a title also 1 (fails today: 2).
- Prompt test: a question naming #N puts that card's line from issues.md in the prompt.
- Routing test set: about 20 past questions from receptionist-chats.jsonl (sanitized) with the expected ROUTE (#N, new, none), run against the real model by hand before and after, so speed does not cost routing quality.
- Live: the new log fields give the median and p90; a health check flags p90 over 20 s.
