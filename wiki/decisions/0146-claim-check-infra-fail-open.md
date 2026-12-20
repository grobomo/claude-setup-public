# 0146: the claim check allows a post when the model call itself fails
<!-- Index: 0146 Claim check: a model-call failure allows the post on structural checks only -->
Topics: workers security

Status: accepted, 2026-12-20 (card #1670, part of P0 #1420). Amends the "fails closed" rule of [0140](0140-verify-claims-before-posting.md) for infrastructure failures only.

Context: after #1664, 6 of 7 checks in flow-claims.jsonl were refused. The same text gave "not strict JSON", then a pass by hand (27 s), then "model timed out" (90 s). Manager replies, send-backs and the QA notes could not be posted: the check stopped the work it was meant to protect, and it refused for reasons that say nothing about the text.

Options:
1. Keep failing closed on every model problem (today). Safe against a false claim, but a model outage stops the pipeline.
2. Retry only, still refuse after it. Fewer stalls, but an outage of a few minutes still stops every post.
3. Retry once, then allow on the structural checks only (an Evidence:/Sources: line whose entries all resolve) and log "unchecked": true. A model "no"/"unclear" still refuses.
4. Turn the check off when the model is slow (no log, no structure). Loses the evidence-resolves guard.

Choice: 3. Each try gets half of CHECK_CLAIMS_TIMEOUT, so the total stays at the old 90 s. Every failed try is kept in claims-raw/ (stdout, stderr, exit code, seconds) and its path is the "raw" field of the metric row, so a failure can be read afterwards instead of guessed.

Why: the check exists to catch claims the evidence does not support. A timeout is not such a finding. The structural part (an entry is present and resolves) needs no model and still catches the commonest fault, a claim with nothing behind it. What fail-open gives up: during an outage a false claim with a real but unrelated entry gets through. The "unchecked" outcome makes that visible: `tools/check-claims --counts` prints allow, refuse and unchecked counts, and a high unchecked share is the sign the model path is broken. A reply with no Evidence entry at all is still refused when the model is down.

Revisit if unchecked passes are more than a few percent of checks over a week.
