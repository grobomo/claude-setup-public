# 0293: daily cap on new asks, the rest in one digest
<!-- Index: 0293 secretary say holds new asks past ASK_DAY_MAX a day for one digest (#2085) -->
Topics: wiki-and-docs

Status: accepted, 2026-12-30 (card #2085, daily reflection 2026-12-22). Adds to 0258; does not replace it.

Context: 229 of 232 questions in a day went unanswered, median answer 2.9 h. 0258 caps the number of OPEN asks (15), but a day of quick answers or auto-closes can still post hundreds.

Options:
1. Do nothing.
2. Refuse over the cap (as 0258): the agent loses the question.
3. Hold the question in STATE/ask-digest.jsonl, exit 4 "queued for digest", and post one digest comment a day.

Choice: 3. `secretary say` counts today's (UTC) non-exempt asks, one per issue. At ASK_DAY_MAX (default 15) a NEW ask is queued, the card moves to Waiting on user as for a posted ask, and say exits 4. `secretary digest` (clock job `secretary-digest`, 09:00 Chicago) posts one comment, one line per held ask, and empties the file. Target: SECRETARY_DIGEST_TARGET (OWNER/NAME#N), else the P0 card; with neither, it keeps the queue and fails.

Exempt, they always post: approval asks (text naming gsu, sudo, secret or deploy), ok|problem, the approval-queue batch ask, the P0 card, a repeat of an open ask, `--decided`, `--withdraw`.

Why: the user sees at most 15 asks plus approvals plus one digest. Nothing needing permission is held, and nobody gains the power to decide. Callers: `board secretary_say` and `approval-queue` treat 4 as queued, not failed; the other say callers use `--no-ask` or post exempt asks.

Check in a week: asks posted per day <= 15 plus approvals, answered share >= 20%, median answer < 2.9 h. Under 5% answered: the cap is not the issue; check whether the user reads the app.
