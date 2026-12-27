# 0242: Claude logins renew in 3 batches, 5 days before the first expiry
<!-- Index: 0242 Logins renew in 3 batches A B C (#3504) -->
Topics: workers

Status: accepted, 2026-12-27 (card #3504, planner draft dl-6ab56de6, part of #1728).

## Context
Each setup-token login needs the user to paste a code (a "# needs-input:" card, #3485). Renewing all six accounts at once is one long approval; renewing each alone is six.

## Options
1. All six at once.
2. One card per account.
3. Three batches of two accounts.

## Choice
Option 3. Batch A: claude, claude2. Batch B: claude3, claude4. Batch C: claude5, claude6. Each batch is renewed 5 days before the first login of the batch ends. Its steps file holds "# not-before: ISO-UTC" (tools/approval-queue) so the card stays out of the gsu plan until then; the ask shows the time in CST.

## Why
Two logins per code round keeps each approval short, and the 5-day margin leaves time to retry if a login fails. Undo: revert the PR.
