# Plan: worker autonomy (#275)
<!-- Index: Worker autonomy (#275) || built -->

Status: done 2026-12-13. All six changes shipped (FLAG routing, no plan gate, prompt rewrite, worker-notes, decision [0050](../decisions/0050-workers-plan-their-own-cards.md)).

## Goal

The user, #275 (2026-12-13): workers must be "as empowered
and intelligent and autonomous" as the manager, "not
scripts that only follow a tightly structured workflow".
They may make mistakes and learn from corrections, and
raise flags when stuck; the manager fixes it or asks the
user. Automate the steps and document why.

## Why the current gate exists (and why it goes)

route-start refuses a card without a manager Plan or an
L1 Brief. History: first the manager's Plan (so the
manager stayed in control), then L1 Briefs (decision
0048, because the Plan gate idled claude2). Neither is
the real safety. The real guards are:

- the worker's separate Linux user (no sudo, own home);
- the deny check in tools/worker_card.py (sudo, secrets,
  publishing, /etc ...), at label and at start;
- the PR gate: CI plus manager review; workers never
  merge or push to main.

So the Plan/Brief gate costs idle time and buys nothing.

## Changes

1. route-start: a missing Plan/Brief is no longer a
   refusal. The prompt says "No plan yet: write your own"
   and the worker puts its plan at the top of the PR body
   ("## Plan": reading of the card, design, why). A
   manager Plan or L1 Brief, when present, is still given
   as context. The owner-author and deny checks stay.
2. Prompt rewrite (RULES and FIX_RULES): goals and
   boundaries first, then judgement. Keep only rules that
   protect something (security list, never merge, branch,
   no live services, untrusted DATA fence, status lines);
   drop step-by-step recipes and the "about 300 lines"
   cap (replaced by "split work that does not fit one
   reviewable PR; say how in the PR").
3. FLAG instead of asking the user directly: a worker that
   is blocked (cannot fix, unsure, needs a decision)
   ends with "FLAG: ..." (DECISION: still accepted as an
   alias). The router records it as a flag for the
   MANAGER (STATE/worker-flags.jsonl), not as a user
   question. tools/worker-alarm (plan worker-idle-alarm)
   shows open flags; the manager fixes or escalates via
   secretary say with an ask marker.
4. Learning loop: [wiki/worker-notes.md](../worker-notes.md), one entry per
   correction the manager makes in review ("what was
   wrong, the rule of thumb"). The prompt tells the
   worker to read it first. Added by the manager when
   requesting changes or fixing a worker PR.
5. Decision record 0050 (0049 was taken): supersedes the start gate part
   of 0048 (L1 still triages and may brief; a brief is
   help, not a gate).
6. dispatch-queued-cards: labelling no longer waits on
   writing a Brief (the Brief becomes best effort).

## Review findings folded in

- Comments never reach the worker prompt: only title,
  body and an owner Plan/Brief, all deny-checked. Keep
  it so (no "all comments" context).
- The deny regex is best effort, not the main guard;
  the DATA fence stays in the rewritten prompt.
- FLAG text goes through clean() (no links, @, markers,
  500 chars); worker-flags.jsonl keeps the last 200.
- No flag loop: a flagged card loses worker-ok and
  stays in Queued; the manager relabels after fixing.
- Flag checked before the PR check; a fix run may flag
  too (FIX_RULES gets FLAG:).
- Order: FLAG routing (3) ships before the gate goes
  (1), so a blocked worker never dies silently into
  MAX_FAILS.
- dispatch-queued-cards: drop the "needs a Brief"
  priority with the gate.

## Not changed (security boundary, the user's rule)

Deny list, separate users, PR review, STOP-ALL, sudo.

## Tests

- route-start: card with no Plan/Brief starts; prompt
  says "write your own"; Plan wins over Brief; deny
  check still refuses; other-author card still refused.
- router: last message "FLAG: x" -> flag row, no user
  ask; "DECISION: x" same; no flag -> nothing.
- FLAG with a link/@/marker -> cleaned; with an open
  PR -> flag wins; flagged card not re-dispatched.
- Deny word only in the Brief -> still refused.
- Mutants: restore the no-plan die; route FLAG to "ask";
  skip clean(); keep worker-ok on flag.
