# 0234: Link summary limits: 20 a day, 3 at once, one retry (#3372)
<!-- Index: 0234 Link summary limits: LOOKUP_DAILY_MAX, parallel cap, one retry || accepted -->
Topics: comms-app

Status: accepted (2026-12-26). Builds on decision 0049 (link tap menu).

## Context
A tapped link runs a fetcher plus a tool-less Haiku summarizer (decision 0033). One run at a time made a second tap fail with 429 while the first ran, and a failed run (exit 1, bad output) needed a manual tap again.

## Options
- A. Keep one at a time, no retry. Rejected: taps on several links lose, and a transient failure looks broken.
- B. Unlimited parallel. Rejected: each run is a fetch plus a model call under a RAM-capped scope; a burst could pass the cap.
- C. 3 at once, retry a failed run once, free the slot on every exit. Chosen.

## Choice
- `LOOKUP_PARALLEL` (default 3): a non-blocking semaphore; the 4th tap gets 429 at once. The slot is released in `finally`, so a failure or crash never holds it.
- A run that fails with 502 (fetcher or summarizer error, bad output) is retried once by the server. A timeout (504, 250 s) is not retried: a second wait would double it. One log row per tap, so a retry does not use a second daily slot.
- `LOOKUP_DAILY_MAX` keeps its default of 20 a day.

## Why
- LOOKUP_DAILY_MAX protects the model budget and the fetch egress: every run costs tokens, and a loop or a leaked token could burn them. It counts taps that ran, not cached hits (#1289).
- The parallel cap protects the host: memory (the scope cap) and the outbound fetches, while 3 covers a person tapping a few links in a row.
- Known gap: the daily check happens before the run and the row is written after, so 3 parallel taps at the limit can overshoot by at most 2. Accepted: the cap is a cost guard, not a security boundary.
