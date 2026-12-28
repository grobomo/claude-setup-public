# 0257: cap open asks in `secretary say`
<!-- Index: 0257 secretary say refuses a new ask at 15 open asks (#1534) -->
Topics: wiki-and-docs

Status: accepted, 2026-12-20 (card #1534, daily reflection 2026-12-19).

Context: 105 of 106 asks were unanswered, the median answer took 6.6 h, and re-asks fed the Stop-hook bursts. `no_reask` only catches the same question, not new ones piling up.

Options:
1. Do nothing; rely on no_reask.
2. Cap open asks; refuse new ones above the cap (exit 2) and point to the #452 decide path.
3. Auto-expire old asks (hides questions silently).

Choice: 2. `secretary say` counts open asks across repos with the same `asked()` test (outbox minus replies). At or above SECRETARY_MAX_OPEN_ASKS (default 15) a NEW ask is refused with exit 2. Exempt: the P0 card (STATE/P0), the ok|problem Verify buttons, the approval-queue batch ask (queue-ask hash), and a repeat of an ask already open on that issue. `secretary open-asks` lists open asks oldest first so the manager can decide or close stale ones.

Why: the agent makes its own reversible calls (Decision (manager's call), #452) instead of queueing them on the user. It only restricts what can be posted; no security boundary changes. Risk: a real question waits; the P0 exemption and the decide path limit that. Check in a week: open asks <= 15, answer rate >= 30%.
