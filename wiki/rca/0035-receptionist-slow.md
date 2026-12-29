# 0035: receptionist replies are slow
<!-- Index: RCA 0035: receptionist replies take 10-54 s (#4026) -->
Topics: comms-app
Found: 2026-12-29 00:26 CST, by the user ("I would just like it to be faster"), card #4026 (part of #1728). Fix: a later card, see [decision 0281](../decisions/0281-receptionist-reply-time.md).

## Symptom
POST /api/chat took 9.6-35 s (2026-12-28 20:25-22:55 CST), then 21-54 s (23:38-00:35 CST). Tokens per turn rise in steps of about 80k, and cost_usd grows within one session id. Source: the card's measurements from the live journal and `receptionist-chats.jsonl` (fields `tokens`, `cost_usd`).

## What could not be measured, and why
The card asked for duration_ms, duration_api_ms, num_turns, the follow-up call and the time before the CLI starts per turn. The turn code keeps none of them: `chat()` in modules/comms-app/serve-comms-app.py writes only at, sid, q, a, routed, tokens, cost_usd and pics to the log; the CLI JSON result (which has `duration_ms`, `duration_api_ms`, `num_turns`) is dropped after parsing. The live journal and log are on the service account, not readable from a worker account. So the split below (tool rounds vs. context vs. startup) is from the code and the token steps, not a timed breakdown. Logging those fields is fix step 1.

## Cause chain (5 whys)
1. Why slow? One reply is several model calls in a row: `--max-turns 6` allows up to 6 tool rounds, each a full haiku API round trip, and a new request without a Title line makes a second `claude -p` (`TITLE_ASK`, #3880).
2. Why so many tool rounds? RECEPTION_PROMPT says "Before answering a question, Grep all files here (wiki/, issues.md, recent.md) ... Never say you have not checked something: check it." The folder is a full wiki copy (2787 .md files, 14 MB on main), so a Grep returns many hits and the model reads files to narrow them down.
3. Why does the context grow? Each turn runs with `--resume sid`, so all earlier questions plus every earlier tool result (Grep and Read output) is sent again on every API round. The session is only reset after CHAT_MAX_TURNS = 30 turns. The ~80k steps per turn match a few large tool outputs added per turn and re-read on each of the next rounds.
4. Why does that cost time and not only tokens? Each round sends the whole context; cached input is cheaper but still processed, and resume loads and parses the whole transcript first (community reports of slow resume on large transcripts: claudeissues.com/issue/24457, claudeissues.com/issue/21067; unconfirmed, CLI 2.1.x).
5. Why did the design allow it? The only target was the live-issue-desk plan's "median under 60 s" (wiki/plans/live-issue-desk.md step 7), which the turn still meets; there was no per-turn time log, no tool-round count and no alarm, so the growth was invisible until the user felt it.

Top cause: tool rounds over a re-sent, growing session (whys 2 and 3). The second call is a smaller, only-for-new-requests cost.

## Why tests missed it
Chat tests use a fake CLI that answers at once; no test counts CLI calls or tool rounds per turn.

## Why nobody noticed sooner
No duration in the chat log, no alarm on reply time.

## Fix
See [decision 0281](../decisions/0281-receptionist-reply-time.md): log timings, put the facts in the prompt instead of tool rounds, smaller sessions, no second call.

## Prevention
The fake-CLI call-count test and the reply-time log line from decision 0281, built in the next card.
